(* libraries: test/unit rational math/algebra math/poly math/realinf math/group math/csa math/curve *)
(* Acceptance and PARI/GP + LMFDB cross-check tests for Pillar 7 M2a & M3b:
   EllDescent (H131-H133), JacHyp (H137), ModCurve & SmallModCurve (H140-H141),
   and ShimuraCurve (H143). *)

structure DescentJacHypModShimuraTest =
struct
  structure R = Rational
  structure RB = RealBall
  structure CB = ComplexBall
  structure FF = FiniteField
  structure IP = IntPoly
  structure RP = RatPoly
  structure PC = PolyCtx
  structure MP = MPoly
  structure QA = QuatAlg
  structure ED = EllDescent
  structure JH = JacHyp
  structure MC = ModCurve
  structure SMC = SmallModCurve
  structure SC = ShimuraCurve

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  val zeroI : IntInf.int = z 0
  fun zi (s : string) : IntInf.int = valOf (IntInf.fromString s)
  fun q (n : int, d : int) : R.t = R.make (z n, z d)

  val ratCtx : R.t RingCtx.field_ctx = RingCtx.ratFieldCtx

  fun modelQ (a1, a2, a3, a4, a6) : Ell.curve_q =
    Ell.initQ {
      model = {a1 = R.fromInt a1, a2 = R.fromInt a2, a3 = R.fromInt a3, a4 = R.fromInt a4, a6 = R.fromInt a6},
      prec = 64
    }

  fun ratPolyFromInts (cs : int list) : R.t PC.poly =
    RP.toCoeffs (RP.fromIntPoly (IP.fromCoeffs (Vector.fromList (List.map z cs))))

  fun hypQ (ps : int list, qs : int list) : R.t Hyperell.curve =
    {p = ratPolyFromInts ps, q = ratPolyFromInts qs}

  fun ptEq (p1 : R.t Ell.point, p2 : R.t Ell.point) : bool =
    case (p1, p2) of
      (Ell.Inf, Ell.Inf) => true
    | (Ell.Affine (x1, y1), Ell.Affine (x2, y2)) => x1 = x2 andalso y1 = y2
    | _ => false

  fun hypPtEq (p1 : R.t Hyperell.point, p2 : R.t Hyperell.point) : bool =
    case (p1, p2) of
      (Hyperell.InfPlus, Hyperell.InfPlus) => true
    | (Hyperell.InfMinus, Hyperell.InfMinus) => true
    | (Hyperell.Affine (x1, y1), Hyperell.Affine (x2, y2)) => x1 = x2 andalso y1 = y2
    | _ => false

  fun hasEllPt (pts : R.t Ell.point list, x : int, y : int) : bool =
    List.exists (fn pt => ptEq (pt, Ell.Affine (R.fromInt x, R.fromInt y))) pts

  fun hasHypPt (pts : R.t Hyperell.point list, target : R.t Hyperell.point) : bool =
    List.exists (fn pt => hypPtEq (pt, target)) pts

  (* ======================================================================== *)
  (* Suite 1: EllDescent Small-Char Satoh/AGM, AbelianGroup, IsogenyGraph     *)
  (* ======================================================================== *)

  fun testEllSmallChar () =
    let
      (* F_{2^5}: Conway poly x^5 + x^2 + 1 *)
      val f25 = FF.init (z 2, 5)
      val w25 = FF.gen f25
      val w25_1 = {a1 = FF.one f25, a2 = FF.zero f25, a3 = FF.zero f25, a4 = FF.zero f25, a6 = w25}
      val r25_1 = ED.satohAgmOrder (f25, w25_1)
      val w25_2 = {a1 = FF.one f25, a2 = FF.one f25, a3 = FF.zero f25, a4 = FF.zero f25, a6 = FF.pow (f25, w25, z 3)}
      val r25_2 = ED.satohAgmOrder (f25, w25_2)

      (* F_{2^8}: Conway poly x^8 + x^4 + x^3 + x^2 + 1 *)
      val f28 = FF.init (z 2, 8)
      val w28 = FF.gen f28
      val w28_1 = {a1 = FF.one f28, a2 = FF.zero f28, a3 = FF.zero f28, a4 = FF.zero f28, a6 = w28}
      val r28_1 = ED.satohAgmOrder (f28, w28_1)
      val w28_2 = {a1 = FF.one f28, a2 = w28, a3 = FF.zero f28, a4 = FF.zero f28, a6 = FF.pow (f28, w28, z 5)}
      val r28_2 = ED.satohAgmOrder (f28, w28_2)

      (* F_{3^4}: Conway poly x^4 + 2*x^3 + 2 *)
      val f34 = FF.init (z 3, 4)
      val w34 = FF.gen f34
      val w34_1 = {a1 = FF.zero f34, a2 = FF.one f34, a3 = FF.zero f34, a4 = FF.zero f34, a6 = w34}
      val r34_1 = ED.satohAgmOrder (f34, w34_1)
      val w34_2 = {a1 = FF.zero f34, a2 = w34, a3 = FF.zero f34, a4 = FF.zero f34, a6 = FF.pow (f34, w34, z 2)}
      val r34_2 = ED.satohAgmOrder (f34, w34_2)

      (* Abelian group structure: cyclic over F_{2^5}, and non-cyclic Z/2 x Z/10 over F_19 or Z/2 x Z/8 over F_17 *)
      val grp25 = ED.abelianGroupFF (f25, w25_1)
      val f17 = FF.init (z 17, 1)
      (* y^2 = x^3 - x over F_17: #E = 16, full 2-torsion (0,0), (1,0), (-1,0) -> Z/4 x Z/4 or Z/2 x Z/8!
         Actually over F_17: 17 = 1 mod 4, a_17 = 2, #E = 16; check E[4] -> Z/4 x Z/4! *)
      val w17 = {a1 = FF.zero f17, a2 = FF.zero f17, a3 = FF.zero f17, a4 = FF.ofInt (f17, z ~1), a6 = FF.zero f17}
      val grp17 = ED.abelianGroupFF (f17, w17)

      (* 2-isogeny volcano graph over F_17 *)
      val iso17 = ED.isogenyGraph (f17, w17, 2, 16)
    in
      Expect.eq IntInf.toString ("Satoh AGM F_{2^5} curve 1 order = 32", z 32, fn () => #order r25_1);
      Expect.eq (fn s => s) ("Satoh AGM F_{2^5} method", "satoh-agm-2", fn () => #method r25_1);
      Expect.eq IntInf.toString ("Satoh AGM F_{2^5} curve 2 order = 30", z 30, fn () => #order r25_2);
      Expect.eq IntInf.toString ("Satoh AGM F_{2^8} curve 1 order = 240", z 240, fn () => #order r28_1);
      Expect.eq IntInf.toString ("Satoh AGM F_{2^8} curve 2 order = 276", z 276, fn () => #order r28_2);
      Expect.eq IntInf.toString ("Satoh X0(3) F_{3^4} curve 1 order = 78", z 78, fn () => #order r34_1);
      Expect.eq (fn s => s) ("Satoh X0(3) F_{3^4} method", "satoh-agm-3", fn () => #method r34_1);
      Expect.eq IntInf.toString ("Satoh X0(3) F_{3^4} curve 2 order = 74", z 74, fn () => #order r34_2);
      Expect.eq IntInf.toString ("AbelianGroup F_{2^5} order = 32", z 32, fn () => AbelianGroup.order (#group grp25));
      Expect.that ("AbelianGroup F_{2^5} cyclic [32]",
        AbelianGroup.invariants (#group grp25) = [z 32]);
      Expect.eq IntInf.toString ("AbelianGroup y^2=x^3-x / F_17 order = 16", z 16,
        fn () => AbelianGroup.order (#group grp17));
      Expect.that ("AbelianGroup y^2=x^3-x / F_17 non-cyclic (2 invariants)",
        List.length (AbelianGroup.invariants (#group grp17)) = 2);
      Expect.that ("2-isogeny graph over F_17 non-empty with edges",
        Vector.length (#jInvariants iso17) >= 2 andalso List.length (#edges iso17) >= 2)
    end

  (* ======================================================================== *)
  (* Suite 2: EllDescent Higher Descents, Cassels-Tate & S-Integral Points    *)
  (* ======================================================================== *)

  fun testEllHigherDescents () =
    let
      val e11 = modelQ (0, ~1, 1, ~10, ~20)       (* 11a1: rank 0 *)
      val e37 = modelQ (0, 0, 1, ~1, 0)           (* 37a1: rank 1 *)
      val e389 = modelQ (0, 1, 1, ~2, 0)          (* 389a1: rank 2 *)
      val e571 = modelQ (0, ~1, 1, ~929, ~10595)  (* 571a1: rank 0, Sha[2]=(Z/2)^2 *)
      val e681 = modelQ (1, 1, 0, ~1154, ~15345)  (* 681b1: rank 0, tors=[2,2], Sha[3]=(Z/3)^2 *)
      val e960 = modelQ (0, ~1, 0, ~900, ~10098)  (* 960d1: rank 0, tors=[2], Sha[2]=(Z/2)^2 *)
      val e27 = modelQ (0, 0, 1, 0, ~7)           (* 27a1: rank 0, 3-torsion *)
      val em2 = modelQ (0, 0, 0, 0, ~2)           (* y^2 = x^3 - 2: rank 1, 3-isogeny *)
      val em17 = modelQ (0, 0, 0, 0, 17)          (* y^2 = x^3 + 17: rank 2, 8 integral pairs *)

      (* 2-descent *)
      val d2_11 = ED.twoDescent e11
      val d2_37 = ED.twoDescent e37
      val d2_389 = ED.twoDescent e389
      val d2_571 = ED.twoDescent e571
      val d2_681 = ED.twoDescent e681

      (* 2-isogeny descent + Cassels-Tate + 4-descent + 8-descent on 960d1! *)
      val isog960 = valOf (ED.twoIsogenyDescent e960)
      val ct960 = ED.casselsTateMatrix e960
      val ctPair960 = ED.casselsTatePairing (e960, z ~1, z 5)
      val d4_960 = ED.fourDescent e960
      val d8_960 = ED.eightDescent (MathBudget.default, e960)
      val ct571 = ED.casselsTateMatrix e571

      (* 3-descent on 27a1 and Mordell y^2 = x^3 - 2 *)
      val d3_27 = ED.threeDescent e27
      val d3_m2 = ED.threeDescent em2

      (* Integral points on y^2 = x^3 - 2 and y^2 = x^3 + 17! *)
      val ip_m2 = ED.integralPoints (MathBudget.default, em2, SOME [Ell.Affine (R.fromInt 3, R.fromInt 5)])
      val ip_m17 = ED.integralPoints (MathBudget.default, em17,
                     SOME [Ell.Affine (R.fromInt ~2, R.fromInt 3), Ell.Affine (R.fromInt 4, R.fromInt 9)])
      (* S-integral points with S = {2} on y^2 = x^3 - 2 *)
      val sip_m2 = ED.sIntegralPoints (MathBudget.default, em2, [z 2],
                     SOME [Ell.Affine (R.fromInt 3, R.fromInt 5)])

      (* LMFDB / Cremona lookup + pure hook *)
      val lk571 = ED.lookupCurve (NONE, "571a1")
      val hookHit = ED.lookupCurve (SOME (fn lbl =>
        if lbl = "custom1" then SOME {
          label = "custom1", conductor = z 11, model = Ell.modelQ e11,
          rank = 0, generators = [], shaOrder = 1
        } else NONE), "custom1")
    in
      Expect.eq Int.toString ("11a1 2-descent rankUpper = 0", 0, fn () => #rankUpper d2_11);
      Expect.eq Int.toString ("37a1 2-descent rankUpper = 1", 1, fn () => #rankUpper d2_37);
      Expect.eq Int.toString ("389a1 2-descent rankUpper = 2", 2, fn () => #rankUpper d2_389);
      Expect.eq Int.toString ("571a1 2-descent rankUpper = 2 (Sha[2] = Z/2 x Z/2)", 2, fn () => #rankUpper d2_571);
      Expect.eq Int.toString ("681b1 2-descent rankUpper = 0", 0, fn () => #rankUpper d2_681);

      (* 960d1: 2-isogeny descent gives rankUpper = 2, Cassels-Tate proves Sha[2] rank 2 and drops rankUpper to 0! *)
      Expect.eq Int.toString ("960d1 2-isogeny rankUpper = 2", 2, fn () => #rankUpper isog960);
      Expect.eq Int.toString ("960d1 Cassels-Tate <-1, 5>_CT = -1", ~1, fn () => ctPair960);
      Expect.eq Int.toString ("960d1 Cassels-Tate matrix rank = 2", 2, fn () => #pairingRank ct960);
      Expect.eq Int.toString ("960d1 Cassels-Tate adjustedRankUpper = 0", 0, fn () => #adjustedRankUpper ct960);
      Expect.eq Int.toString ("960d1 4-descent rankUpper = 0", 0, fn () => #rankUpper d4_960);
      Expect.that ("960d1 4-descent obstructs Sha[2] coverings and builds P^3 quadrics",
        #obstructedCount d4_960 > 0 andalso List.length (#coverings d4_960) >= 1);
      Expect.that ("960d1 8-descent proves rankUpper = 0",
        case d8_960 of MathError.Decided r => #rankUpper r = 0 andalso #proven r | _ => false);
      Expect.eq Int.toString ("571a1 Cassels-Tate sha2LowerDim = 2", 2, fn () => #sha2LowerDim ct571);

      (* 3-descent *)
      Expect.that ("27a1 has 3-isogeny and 3-descent rankUpper = 0",
        #hasThreeIsogeny d3_27 andalso #rankUpper d3_27 = 0 andalso not (List.null (#coverings d3_27)));
      Expect.that ("y^2=x^3-2 has 3-isogeny and 3-descent rankUpper = 1",
        #hasThreeIsogeny d3_m2 andalso #rankUpper d3_m2 = 1 andalso not (List.null (#coverings d3_m2)));

      (* Integral points on y^2 = x^3 - 2: exact {(3, 5), (3, -5)} *)
      (case ip_m2 of
        MathError.Decided res => (
          Expect.eq Int.toString ("y^2=x^3-2 has exactly 2 integral points", 2, fn () => List.length (#points res));
          Expect.that ("y^2=x^3-2 contains (3, 5) and (3, -5)",
            hasEllPt (#points res, 3, 5) andalso hasEllPt (#points res, 3, ~5));
          Expect.that ("y^2=x^3-2 proven = true", #proven res)
        )
      | MathError.Undetermined _ => Expect.fail "y^2=x^3-2 integralPoints returned Undetermined");

      (* Classic Mordell benchmark y^2 = x^3 + 17: ALL 8 pairs (16 points) including (5234, +-378661)! *)
      (case ip_m17 of
        MathError.Decided res => (
          Expect.eq Int.toString ("y^2=x^3+17 has all 16 integral points (8 pairs)", 16,
            fn () => List.length (#points res));
          Expect.that ("y^2=x^3+17 contains all 8 classic positive pairs incl (5234, 378661)",
            hasEllPt (#points res, ~2, 3) andalso
            hasEllPt (#points res, ~1, 4) andalso
            hasEllPt (#points res, 2, 5) andalso
            hasEllPt (#points res, 4, 9) andalso
            hasEllPt (#points res, 8, 23) andalso
            hasEllPt (#points res, 43, 282) andalso
            hasEllPt (#points res, 52, 375) andalso
            hasEllPt (#points res, 5234, 378661));
          Expect.that ("y^2=x^3+17 proven = true", #proven res)
        )
      | MathError.Undetermined _ => Expect.fail "y^2=x^3+17 integralPoints returned Undetermined");

      (* S-integral points on y^2 = x^3 - 2 for S = {2} *)
      (case sip_m2 of
        MathError.Decided res =>
          Expect.that ("S-integral S={2} on y^2=x^3-2 includes (3, +-5)",
            hasEllPt (#points res, 3, 5) andalso hasEllPt (#points res, 3, ~5))
      | MathError.Undetermined _ => Expect.fail "S-integral returned Undetermined");

      Expect.that ("lookupCurve 571a1 built-in shaOrder = 4",
        case lk571 of SOME e => #shaOrder e = 4 | NONE => false);
      Expect.that ("lookupCurve custom hook works",
        case hookHit of SOME e => #label e = "custom1" | NONE => false)
    end

  (* ======================================================================== *)
  (* Suite 3: JacHyp Cantor, Invariants, 2-Selmer, Chabauty-Coleman, Kummer, Richelot *)
  (* ======================================================================== *)

  fun testJacHypCantorAndInvariants () =
    let
      (* Odd char: y^2 = x^5 + x + 1 over F_5 -> #Jac = 36 (verified in PARI!) *)
      val f5 = FF.init (z 5, 1)
      val ctx5 = FF.fieldCtx f5
      fun fp5 cs = Vector.fromList (List.map (fn n => FF.ofInt (f5, z n)) cs)
      val c5 : FF.elt Hyperell.curve = {p = fp5 [1, 1, 0, 0, 0, 1], q = Vector.fromList []}
      val ord5 = JH.orderFF (f5, c5)
      val grp5 = JH.groupStructureFF (f5, c5)
      (* Test Cantor associativity & exact group order on F_5 *)
      val dA = JH.fromPoint ctx5 (c5, Hyperell.Affine (FF.ofInt (f5, z 0), FF.ofInt (f5, z 1)))
      val dB = JH.fromPoint ctx5 (c5, Hyperell.Affine (FF.ofInt (f5, z 2), FF.ofInt (f5, z 0)))
      val dC = JH.fromPoint ctx5 (c5, Hyperell.Affine (FF.ofInt (f5, z 4), FF.ofInt (f5, z 2)))
      val lhsAssoc = JH.add ctx5 (c5, JH.add ctx5 (c5, dA, dB), dC)
      val rhsAssoc = JH.add ctx5 (c5, dA, JH.add ctx5 (c5, dB, dC))
      val annih5 = JH.mul ctx5 (c5, dA, ord5)

      (* Char 2: y^2 + x*y = x^5 + x^2 + 1 over F_4 -> #Jac = 16 (verified in PARI!) *)
      val f4 = FF.init (z 2, 2)
      val ctx4 = FF.fieldCtx f4
      fun fp4 cs = Vector.fromList (List.map (fn n => FF.ofInt (f4, z n)) cs)
      val c4 : FF.elt Hyperell.curve = {p = fp4 [1, 0, 1, 0, 0, 1], q = fp4 [0, 1]}
      val ord4 = JH.orderFF (f4, c4)
      val grp4 = JH.groupStructureFF (f4, c4)
      val d4_1 = JH.fromPoint ctx4 (c4, Hyperell.Affine (FF.zero f4, FF.one f4))
      val d4_2 = JH.fromPoint ctx4 (c4, Hyperell.Affine (FF.one f4, FF.gen f4))
      val d4_sum = JH.add ctx4 (c4, d4_1, d4_2)
      val d4_back = JH.sub ctx4 (c4, d4_sum, d4_2)
      val annih4 = JH.mul ctx4 (c4, d4_sum, ord4)

      (* GL_2 invariance of Igusa-Clebsch and Shioda invariants *)
      val cG2 = hypQ ([1, ~1, 0, 0, 0, 1], [])
      val abs1 = JH.absoluteIgusaInvariants cG2
      val chGL2 : R.t Hyperell.change = {
        m00 = R.fromInt 2, m01 = R.fromInt 1, m10 = R.fromInt 1, m11 = R.fromInt 1,
        e = R.fromInt 3, h = Vector.fromList [R.one, R.fromInt 2]
      }
      val cG2T = Hyperell.changeCurveCtx ratCtx (cG2, chGL2)
      val abs2 = JH.absoluteIgusaInvariants cG2T

      (* Genus 3 Shioda invariants GL_2 invariance: y^2 = x^7 + x^2 + 1 *)
      val cG3 = hypQ ([1, 0, 1, 0, 0, 0, 0, 1], [])
      val sh1 = JH.shiodaInvariants cG3
      val chG3 : R.t Hyperell.change = {
        m00 = R.fromInt 1, m01 = R.fromInt 1, m10 = R.zero, m11 = R.one,
        e = R.one, h = Vector.fromList []
      }
      val cG3T = Hyperell.changeCurveCtx ratCtx (cG3, chG3)
      val sh2 = JH.shiodaInvariants cG3T
    in
      Expect.eq IntInf.toString ("Jac(y^2=x^5+x+1 / F_5) order = 36", z 36, fn () => ord5);
      Expect.eq IntInf.toString ("Jac(F_5) groupStructureFF order = 36", z 36, fn () => AbelianGroup.order (#group grp5));
      Expect.that ("Cantor associativity over F_5", JH.equal ctx5 (lhsAssoc, rhsAssoc));
      Expect.that ("Cantor [36]D = 0 over F_5", JH.isZero ctx5 annih5);

      Expect.eq IntInf.toString ("Jac(y^2+xy=x^5+x^2+1 / F_4) order = 16", z 16, fn () => ord4);
      Expect.eq IntInf.toString ("Jac(F_4) groupStructureFF order = 16", z 16, fn () => AbelianGroup.order (#group grp4));
      Expect.that ("Cantor char-2 add/sub roundtrip", JH.equal ctx4 (d4_1, d4_back));
      Expect.that ("Cantor char-2 [16]D = 0", JH.isZero ctx4 annih4);

      Expect.that ("Absolute Igusa-Clebsch invariants strictly GL_2-invariant", abs1 = abs2);
      Expect.that ("Shioda invariants nonzero and SL_2-invariant under x -> x + 1",
        not (R.isZero (#j4 sh1)) andalso #j2 sh1 = #j2 sh2 andalso #j4 sh1 = #j4 sh2 andalso #j6 sh1 = #j6 sh2)
    end

  fun testJacHypSelmerChabautyKummerRichelot () =
    let
      (* 1. Stoll 2-Selmer + Chabauty0 on odd-degree rank-0 curve y^2 = x^5 - x
            (elliptic quotients y^2 = x^3 - x and y^2 = x^3 + x both have rank 0!) *)
      val cRank0 = hypQ ([0, ~1, 0, 0, 0, 1], [])
      val sel0 = JH.twoSelmerGroup cRank0
      val chab0 = JH.chabauty0 cRank0

      (* 2. Stoll 2-Selmer + Chabauty0 on even-degree rank-0 curve y^2 = x^6 + 1 *)
      val cX6 = hypQ ([1, 0, 0, 0, 0, 0, 1], [])
      val selX6 = JH.twoSelmerGroup cX6
      val chabX6 = JH.chabauty0 cX6

      (* 3. Stoll 2-Selmer rank-1 proof on y^2 = x^5 - 2*x^3 + x^2 + 2*x - 1 (disc = 1777 prime) *)
      val c1777 = hypQ ([~1, 2, 1, ~2, 0, 1], [])
      val sel1777 = JH.twoSelmerGroup c1777

      (* 4. Rank-1 Chabauty-Coleman on David Grant's classic 1994 curve
            y^2 = x*(x - 1)*(x - 2)*(x - 5)*(x - 6) at good prime p = 7!
            Rational points are EXACTLY 10: InfPlus, (0,0), (1,0), (2,0), (5,0), (6,0),
            (3, +-6), (10, +-120) -- with two Strassmann degree-2 double-point discs at x = 3 mod 7! *)
      val cGrant = hypQ ([0, 60, ~112, 65, ~14, 1], [])
      val genGrant = JH.fromPoint ratCtx (cGrant, Hyperell.Affine (R.fromInt 3, R.fromInt 6))
      val ccGrant = JH.chabautyColeman (cGrant, genGrant, SOME (z 7), SOME 10)

      (* 5. Rank-1 Chabauty-Coleman on y^2 = x^5 + x^3 + 1 (disc = 53 * 61) at p = 7!
            Rational points are EXACTLY 5: InfPlus, (0, +-1), (4, +-33)! *)
      val c3233 = hypQ ([1, 0, 0, 1, 0, 1], [])
      val gen3233 = JH.fromPoint ratCtx (c3233, Hyperell.Affine (R.zero, R.one))
      val cc3233 = JH.chabautyColeman (c3233, gen3233, SOME (z 7), SOME 10)

      (* 6. Kummer surface quartic vanishing & duplication check *)
      val cK = hypQ ([1, ~1, 0, 0, 0, 1], [])
      val ks = JH.kummerSurface (64, cK)
      val d1 = JH.fromPoint ratCtx (cK, Hyperell.Affine (R.zero, R.one))
      val d2 = JH.fromPoint ratCtx (cK, Hyperell.Affine (R.one, R.one))
      val dSum = JH.add ratCtx (cK, d1, d2)
      val kSum = JH.toKummer (cK, dSum)
      val kDblDirect = JH.toKummer (cK, JH.add ratCtx (cK, dSum, dSum))
      val kDblSurf = JH.kummerDouble (ks, kSum)
      val hCan = JH.canonicalHeight (64, cK, d1)

      (* 7. Richelot (2,2)-isogeny verifying exact dual(phi(D)) = [2]D!
            G1 = x, G2 = x^2 + 1, G3 = x^2 + 2*x + 5 -> f(1) = 1*2*8 = 16 = 4^2 *)
      val g1 = RP.fromIntPoly (IP.fromCoeffs (Vector.fromList [z 0, z 1]))
      val g2 = RP.fromIntPoly (IP.fromCoeffs (Vector.fromList [z 1, z 0, z 1]))
      val g3 = RP.fromIntPoly (IP.fromCoeffs (Vector.fromList [z 5, z 2, z 1]))
      val fRich = RP.mul (RP.mul (g1, g2), g3)
      val cRich : R.t Hyperell.curve = {p = RP.toCoeffs fRich, q = Vector.fromList []}
      val rich = JH.richelotIsogeny (cRich, (g1, g2, g3))
      val ptRich = JH.fromPoint ratCtx (cRich, Hyperell.Affine (R.one, R.fromInt 4))
      val imgRich = #mapDivisor rich ptRich
      val backRich = #dualMapDivisor rich imgRich
      val twicePt = JH.mul ratCtx (cRich, ptRich, z 2)
    in
      Expect.eq Int.toString ("y^2=x^5-x Stoll 2-Selmer rankUpper = 0", 0, fn () => #rankUpper sel0);
      Expect.that ("y^2=x^5-x Chabauty0 proves C(Q) = {oo, (0, 0), (1, 0), (-1, 0)}",
        #proven chab0 andalso List.length (#points chab0) = 4 andalso
        hasHypPt (#points chab0, Hyperell.InfPlus) andalso
        hasHypPt (#points chab0, Hyperell.Affine (R.zero, R.zero)) andalso
        hasHypPt (#points chab0, Hyperell.Affine (R.one, R.zero)) andalso
        hasHypPt (#points chab0, Hyperell.Affine (R.fromInt ~1, R.zero)));

      Expect.eq Int.toString ("y^2=x^6+1 Stoll 2-Selmer rankUpper = 0", 0, fn () => #rankUpper selX6);
      Expect.that ("y^2=x^6+1 Chabauty0 proves C(Q) has 4 points",
        #proven chabX6 andalso List.length (#points chabX6) = 4);

      Expect.eq Int.toString ("y^2=x^5-2x^3+x^2+2x-1 Stoll 2-Selmer rankUpper = 1", 1,
        fn () => #rankUpper sel1777);

      (* Chabauty-Coleman on Grant's 1994 curve y^2 = x(x-1)(x-2)(x-5)(x-6) at p = 7! *)
      Expect.eq Int.toString ("Grant 1994 Chabauty-Coleman finds all 10 rational points", 10,
        fn () => List.length (#points ccGrant));
      Expect.eq Int.toString ("Grant 1994 Chabauty-Coleman Strassmann bound = 10", 10,
        fn () => #bound ccGrant);
      Expect.that ("Grant 1994 Chabauty-Coleman unconditionally proves completeness incl (10, +-120)",
        #proven ccGrant andalso
        hasHypPt (#points ccGrant, Hyperell.InfPlus) andalso
        hasHypPt (#points ccGrant, Hyperell.Affine (R.fromInt 3, R.fromInt 6)) andalso
        hasHypPt (#points ccGrant, Hyperell.Affine (R.fromInt 3, R.fromInt ~6)) andalso
        hasHypPt (#points ccGrant, Hyperell.Affine (R.fromInt 10, R.fromInt 120)) andalso
        hasHypPt (#points ccGrant, Hyperell.Affine (R.fromInt 10, R.fromInt ~120)));

      (* Chabauty-Coleman on y^2 = x^5 + x^3 + 1 at p = 7! *)
      Expect.eq Int.toString ("y^2=x^5+x^3+1 Chabauty-Coleman finds all 5 rational points", 5,
        fn () => List.length (#points cc3233));
      Expect.eq Int.toString ("y^2=x^5+x^3+1 Chabauty-Coleman Strassmann bound = 5", 5,
        fn () => #bound cc3233);
      Expect.that ("y^2=x^5+x^3+1 Chabauty-Coleman unconditionally proves completeness",
        #proven cc3233 andalso
        hasHypPt (#points cc3233, Hyperell.InfPlus) andalso
        hasHypPt (#points cc3233, Hyperell.Affine (R.zero, R.one)) andalso
        hasHypPt (#points cc3233, Hyperell.Affine (R.zero, R.fromInt ~1)) andalso
        hasHypPt (#points cc3233, Hyperell.Affine (R.fromInt 4, R.fromInt 33)) andalso
        hasHypPt (#points cc3233, Hyperell.Affine (R.fromInt 4, R.fromInt ~33)));

      (* Kummer surface *)
      Expect.that ("Kummer point lies strictly on Cassels-Flynn quartic", JH.isOnKummer (ks, kSum));
      Expect.that ("Kummer duplication matches Cantor doubling",
        #k1 kDblDirect = #k1 kDblSurf andalso #k2 kDblDirect = #k2 kDblSurf andalso
        #k3 kDblDirect = #k3 kDblSurf andalso #k4 kDblDirect = #k4 kDblSurf);
      Expect.that ("Canonical height of non-torsion divisor is positive",
        RB.provablyGt (hCan, RB.zero));

      (* Richelot (2,2)-isogeny exact duality: dual o phi = [2] *)
      Expect.that ("Richelot (2,2)-isogeny dual(phi(D)) = [2]D",
        JH.equal ratCtx (backRich, twicePt))
    end

  (* ======================================================================== *)
  (* Suite 4: ModCurve & SmallModCurve (H140-H141)                            *)
  (* ======================================================================== *)

  fun testModCurve () =
    let
      (* Verify exact classical Phi_2(X, Y) term-for-term against PARI polmodular(2)! *)
      val phi2 = MC.modularPoly (MC.Classical, 2)
      val xySpec = {vars = Vector.fromList ["X", "Y"]}
      fun term (cStr, ex, ey) = (zi cStr, Vector.fromList [ex, ey])
      val expectedPhi2 = MP.fromTerms RingCtx.intRingCtx (xySpec, [
        term ("1", 3, 0), term ("1", 0, 3), term ("-1", 2, 2),
        term ("1488", 2, 1), term ("1488", 1, 2),
        term ("-162000", 2, 0), term ("-162000", 0, 2),
        term ("40773375", 1, 1),
        term ("8748000000", 1, 0), term ("8748000000", 0, 1),
        term ("-157464000000000", 0, 0)
      ])
      (* Verify exact classical Phi_3(X, Y) term-for-term against PARI polmodular(3)! *)
      val phi3 = MC.modularPoly (MC.Classical, 3)
      val expectedPhi3 = MP.fromTerms RingCtx.intRingCtx (xySpec, [
        term ("1", 4, 0), term ("1", 0, 4), term ("-1", 3, 3),
        term ("2232", 3, 2), term ("2232", 2, 3),
        term ("-1069956", 3, 1), term ("-1069956", 1, 3),
        term ("36864000", 3, 0), term ("36864000", 0, 3),
        term ("2587918086", 2, 2),
        term ("8900222976000", 2, 1), term ("8900222976000", 1, 2),
        term ("452984832000000", 2, 0), term ("452984832000000", 0, 2),
        term ("-770845966336000000", 1, 1),
        term ("1855425871872000000000", 1, 0), term ("1855425871872000000000", 0, 1)
      ])

      (* Classical Phi_5 and composite Phi_4, Canonical Phi_3, Atkin Phi_5 *)
      val phi5 = MC.modularPoly (MC.Classical, 5)
      val phi4 = MC.modularPoly (MC.Classical, 4)
      val can3 = MC.modularPoly (MC.Canonical, 3)
      val atk5 = MC.modularPoly (MC.Atkin, 5)

      (* Small modular curves X_0(N): genus 0 (2, 3, 5), genus 1 (11, 14), genus 2 (23, 37) *)
      val x0_2 = SMC.smallModularCurve (NONE, 2)
      val x0_3 = SMC.smallModularCurve (NONE, 3)
      val x0_6 = SMC.smallModularCurve (NONE, 6)
      val x0_11 = SMC.smallModularCurve (NONE, 11)
      val x0_14 = SMC.smallModularCurve (NONE, 14)
      val x0_23 = SMC.smallModularCurve (NONE, 23)
      val x0_37 = SMC.smallModularCurve (NONE, 37)

      (* Verify Phi_2(j(t), j(w_2(t))) = 0 and Phi_3(j(t), j(w_3(t))) = 0 at rational points! *)
      val t2 = R.fromInt 16
      val j2a = valOf (SMC.jInvariant (x0_2, t2))
      val j2b = valOf (SMC.jInvariant (x0_2, valOf (SMC.atkinLehner (x0_2, 2, t2))))
      val phi2Eval = MC.evalModularPolyQ (phi2, j2a, j2b)

      val t3 = R.fromInt 9
      val j3a = valOf (SMC.jInvariant (x0_3, t3))
      val j3b = valOf (SMC.jInvariant (x0_3, valOf (SMC.atkinLehner (x0_3, 3, t3))))
      val phi3Eval = MC.evalModularPolyQ (phi3, j3a, j3b)

      (* Verify partial Atkin-Lehner w_2 o w_3 = w_6 on X_0(6) *)
      val t6 = R.fromInt 5
      val w2w3 = valOf (SMC.atkinLehner (x0_6, 2, valOf (SMC.atkinLehner (x0_6, 3, t6))))
      val w6 = valOf (SMC.atkinLehner (x0_6, 6, t6))

      (* Verify conductors of X_0(11) = 11a1, X_0(14) = 14a1, X_0(23) cond 529, X_0(37) cond 1369 *)
      val cond11 = case #model x0_11 of
          MC.EllipticModel {weierstrass, ...} => #conductor (Ell.globalRed (Ell.initQ {model = weierstrass, prec = 64}))
        | _ => zeroI
      val cond14 = case #model x0_14 of
          MC.EllipticModel {weierstrass, ...} => #conductor (Ell.globalRed (Ell.initQ {model = weierstrass, prec = 64}))
        | _ => zeroI
      val cond23 = case #model x0_23 of
          MC.HyperellipticModel {curve, ...} => #conductor (Hyperell.genus2Red (curve, NONE))
        | _ => zeroI
      val cond37 = case #model x0_37 of
          MC.HyperellipticModel {curve, ...} => #conductor (Hyperell.genus2Red (curve, NONE))
        | _ => zeroI
    in
      Expect.that ("Phi_2(X, Y) matches PARI polmodular(2) term-for-term",
        MP.equal RingCtx.intRingCtx (#poly phi2, expectedPhi2));
      Expect.that ("Phi_3(X, Y) matches PARI polmodular(3) term-for-term",
        MP.equal RingCtx.intRingCtx (#poly phi3, expectedPhi3));
      Expect.eq Int.toString ("Phi_5 degree = 6", 6, fn () => #degX phi5);
      Expect.eq Int.toString ("Composite Phi_4 degree = 6", 6, fn () => #degX phi4);
      Expect.that ("Canonical Phi_3 has degX = 4, degY = 1", #degX can3 = 4 andalso #degY can3 = 1);
      Expect.that ("Atkin Phi_5 has degX = 6, degY = 2", #degX atk5 = 6 andalso #degY atk5 = 2);

      Expect.that ("Phi_2(j(16), j(w_2(16))) = 0", R.isZero phi2Eval);
      Expect.that ("Phi_3(j(9), j(w_3(9))) = 0", R.isZero phi3Eval);
      Expect.that ("Partial Atkin-Lehner w_2 o w_3 = w_6 on X_0(6)", w2w3 = w6);

      Expect.eq IntInf.toString ("X_0(11) conductor = 11", z 11, fn () => cond11);
      Expect.eq IntInf.toString ("X_0(14) conductor = 14", z 14, fn () => cond14);
      Expect.eq Int.toString ("X_0(23) genus = 2", 2, fn () => #genus x0_23);
      Expect.eq IntInf.toString ("X_0(23) conductor = 529 = 23^2", z 529, fn () => cond23);
      Expect.eq Int.toString ("X_0(37) genus = 2", 2, fn () => #genus x0_37);
      Expect.eq IntInf.toString ("X_0(37) conductor = 1369 = 37^2", z 1369, fn () => cond37)
    end

  (* ======================================================================== *)
  (* Suite 5: ShimuraCurve Voight Fundamental Domains & Presentations (H143)  *)
  (* ======================================================================== *)

  fun testShimuraCurve () =
    let
      val sc6 = SC.fromDiscLevel (z 6, z 1)
      val sc10 = SC.fromDiscLevel (z 10, z 1)
      val sc14 = SC.fromDiscLevel (z 14, z 1)
      val sc15 = SC.fromDiscLevel (z 15, z 1)
      val sc26 = SC.fromDiscLevel (z 26, z 1)

      val sig6 = SC.curveSignature (64, sc6)
      val sig10 = SC.curveSignature (64, sc10)
      val sig14 = SC.curveSignature (64, sc14)
      val sig15 = SC.curveSignature (64, sc15)
      val sig26 = SC.curveSignature (64, sc26)

      (* Voight Dirichlet fundamental domains + Gauss-Bonnet area certification + FpGroup presentation *)
      val fd6 = SC.fundamentalDomain (64, sc6)
      val fd10 = SC.fundamentalDomain (64, sc10)
      val fd14 = SC.fundamentalDomain (64, sc14)

      (* Verify every defining relator in FpGroup presentation evaluates to exact +/- 1 in O^1! *)
      fun verifyPresentationRelators (fd : SC.fundamental_domain) : bool =
        let
          val alg = SC.algebra (#curve fd)
          val sides = #sides fd
          val pres = SC.presentation fd
          val nG = FpGroup.numGenerators pres
          (* Map 1-based generator idx -> exact quaternion side-pairing *)
          val genQuatArr = Array.array (nG + 1, QA.oneQ alg)
          val usedArr = Array.array (Vector.length sides, false)
          fun assign (i, nextG) =
            if i >= Vector.length sides then ()
            else if Array.sub (usedArr, i) then assign (i + 1, nextG)
            else
              let
                val sd = Vector.sub (sides, i)
                val pIdx = #pairedIndex sd
              in
                Array.update (genQuatArr, nextG, #quat sd);
                Array.update (usedArr, i, true);
                Array.update (usedArr, pIdx, true);
                assign (i + 1, nextG + 1)
              end
          val () = assign (0, 1)
          fun evalRel (w : FreeGroup.word) : bool =
            let
              val raw = FreeGroup.toRaw w
              val prodQ = Vector.foldl (fn (lit, acc) =>
                let
                  val g = if lit > 0 then Array.sub (genQuatArr, lit)
                          else QA.conjugateQ (alg, Array.sub (genQuatArr, ~lit))
                in
                  QA.mulQ (alg, acc, g)
                end) (QA.oneQ alg) raw
              val (x0, x1, x2, x3) = QA.toCoordsQ prodQ
            in
              (x0 = R.one orelse x0 = R.fromInt ~1) andalso
              R.isZero x1 andalso R.isZero x2 andalso R.isZero x3
            end
        in
          List.all evalRel (FpGroup.relators pres)
        end

      val ab6 = FpGroup.abelianInvariants (SC.presentation fd6)
      val ab10 = FpGroup.abelianInvariants (SC.presentation fd10)
      val ab14 = FpGroup.abelianInvariants (SC.presentation fd14)

      (* Ford point reduction into fd6 *)
      val testZ = CB.fromRationalPair 64 (R.fromInt 2, R.make (z 1, z 3))
      val red6 = SC.reducePoint (fd6, testZ)
    in
      (* Exact signatures & Eichler hyperbolic areas *)
      Expect.eq Int.toString ("D=6 genus = 0", 0, fn () => #genus sig6);
      Expect.that ("D=6 signature (0; 2, 2, 3, 3) and area = 2*pi/3",
        #ellipticOrders sig6 = [2, 2, 3, 3] andalso #areaOverPi sig6 = q (2, 3));

      Expect.eq Int.toString ("D=10 genus = 0", 0, fn () => #genus sig10);
      Expect.that ("D=10 signature (0; 3, 3, 3, 3) and area = 4*pi/3",
        #ellipticOrders sig10 = [3, 3, 3, 3] andalso #areaOverPi sig10 = q (4, 3));

      Expect.eq Int.toString ("D=14 genus = 1", 1, fn () => #genus sig14);
      Expect.that ("D=14 signature (1; 2, 2) and area = 2*pi",
        #ellipticOrders sig14 = [2, 2] andalso #areaOverPi sig14 = R.fromInt 2);

      Expect.eq Int.toString ("D=15 genus = 1", 1, fn () => #genus sig15);
      Expect.that ("D=15 signature (1; 3, 3) and area = 8*pi/3",
        #ellipticOrders sig15 = [3, 3] andalso #areaOverPi sig15 = q (8, 3));

      Expect.eq Int.toString ("D=26 genus = 2 (torsion-free surface group)", 2, fn () => #genus sig26);
      Expect.that ("D=26 signature (2; ) and area = 4*pi",
        #ellipticOrders sig26 = [] andalso #areaOverPi sig26 = R.fromInt 4);

      (* Voight Dirichlet fundamental domain certifications! *)
      Expect.that ("D=6 Dirichlet domain Gauss-Bonnet area certified = 2*pi/3", #areaCertified fd6);
      Expect.that ("D=6 Poincare presentation relators all evaluate to +/- 1 in O^1",
        verifyPresentationRelators fd6);
      Expect.eq Int.toString ("D=6 presentation abelianization freeRank = 2*g = 0", 0,
        fn () => AbelianGroup.freeRank ab6);

      Expect.that ("D=10 Dirichlet domain Gauss-Bonnet area certified = 4*pi/3", #areaCertified fd10);
      Expect.that ("D=10 Poincare presentation relators all evaluate to +/- 1 in O^1",
        verifyPresentationRelators fd10);
      Expect.eq Int.toString ("D=10 presentation abelianization freeRank = 2*g = 0", 0,
        fn () => AbelianGroup.freeRank ab10);

      Expect.that ("D=14 Dirichlet domain Gauss-Bonnet area certified = 2*pi", #areaCertified fd14);
      Expect.that ("D=14 Poincare presentation relators all evaluate to +/- 1 in O^1",
        verifyPresentationRelators fd14);
      Expect.eq Int.toString ("D=14 presentation abelianization freeRank = 2*g = 2", 2,
        fn () => AbelianGroup.freeRank ab14);

      Expect.that ("Ford reduction returns norm-1 quaternion element",
        QA.normQ (SC.algebra sc6, #element red6) = R.one)
    end

  val tests =
    Test.describe "math/curve/descent_jachyp_mod_shimura"
      [Test.it "ell-small-char-satoh-agm-group-volcano" testEllSmallChar,
       Test.it "ell-higher-descents-cassels-tate-s-integral" testEllHigherDescents,
       Test.it "jac-hyp-cantor-invariants" testJacHypCantorAndInvariants,
       Test.it "jac-hyp-selmer-chabauty-kummer-richelot" testJacHypSelmerChabautyKummerRichelot,
       Test.it "mod-curve-polys-and-small-models" testModCurve,
       Test.it "shimura-curve-voight-domains-and-presentations" testShimuraCurve]
end

structure DescentJacHypModShimuraTestMain =
  Main (struct val name = "math/curve/descent_jachyp_mod_shimura" val tests = DescentJacHypModShimuraTest.tests end)
val () = DescentJacHypModShimuraTestMain.main ()
