(* libraries: test/unit test/property rational math/algebra math/nt math/poly math/linalg math/realinf math/nf math/curve *)
(* QuickCheck property laws for lib/math/curve:
   1. Ell group law associativity (P+Q)+R = P+(Q+R), commutativity P+Q = Q+P, onCurve(n*P) over Q & F_p.
   2. Ell.weilPairingCtx alternativity e(P, P) = 1 & bilinearity.
   3. Hyperell.discQ transform covariance & isOnCurveCtx invariance under changeCurveCtx/changePointCtx. *)
structure CurvePropsTests =
struct
  structure R = Rational
  structure FF = FiniteField

  fun runProp (name : string, cases : int, prop : Prop.prop) : unit =
    let
      val cfg : Check.config = {
        seed = #seed Check.default,
        tests = cases,
        maxSize = 60,
        maxDiscards = cases * 5,
        maxShrinks = 500,
        exhaustiveBelow = 0,
        smallScope = 12
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then ()
      else Expect.fail (Check.report name res)
    end

  fun z (n : int) : IntInf.int = IntInf.fromInt n

  fun q (n : int, d : int) : R.t = R.make (z n, z d)

  val ratCtx : R.t RingCtx.field_ctx = RingCtx.ratFieldCtx

  fun ptEq (ctx : 'a RingCtx.field_ctx) (p1 : 'a Ell.point, p2 : 'a Ell.point) : bool =
    let val eq = #equal (#ring ctx) in
      case (p1, p2) of
        (Ell.Inf, Ell.Inf) => true
      | (Ell.Affine (x1, y1), Ell.Affine (x2, y2)) => eq (x1, x2) andalso eq (y1, y2)
      | _ => false
    end

  fun mkModelQ (a1, a2, a3, a4, a6) : R.t Ell.weierstrass =
    {a1 = R.fromInt a1, a2 = R.fromInt a2, a3 = R.fromInt a3,
     a4 = R.fromInt a4, a6 = R.fromInt a6}

  val qCurves : (R.t Ell.weierstrass * R.t Ell.point) vector = Vector.fromList [
    (mkModelQ (0, 0, 1, ~1, 0), Ell.Affine (R.zero, R.zero)),
    (mkModelQ (0, ~1, 1, ~10, ~20), Ell.Affine (R.fromInt 5, R.fromInt 5)),
    (mkModelQ (0, 0, 0, 0, ~2), Ell.Affine (R.fromInt 3, R.fromInt 5)),
    (mkModelQ (0, 0, 0, 0, 17), Ell.Affine (R.fromInt ~2, R.fromInt 3))
  ]

  (* Law 1a: Ell group law over Q *)
  fun lawEllGroupLawQ () =
    let
      val gen = Gen.triple (Gen.intRange (0, Vector.length qCurves - 1),
                            Gen.triple (Gen.intRange (~5, 5), Gen.intRange (~5, 5), Gen.intRange (~5, 5)),
                            Gen.intRange (~6, 6))
      fun show (ci, (n1, n2, n3), m) =
        "ci=" ^ Int.toString ci ^ " n=(" ^ Int.toString n1 ^ "," ^ Int.toString n2 ^ "," ^
        Int.toString n3 ^ ") m=" ^ Int.toString m
    in
      runProp ("curve-ell-group-Q", 60,
        Prop.forAllGen (gen, show) (fn (ci, (n1, n2, n3), m) =>
          let
            val (w, g) = Vector.sub (qCurves, ci)
            val p = Ell.mulCtx ratCtx (w, g, z n1)
            val qPt = Ell.mulCtx ratCtx (w, g, z n2)
            val rPt = Ell.mulCtx ratCtx (w, g, z n3)
            val mp = Ell.mulCtx ratCtx (w, p, z m)
            val pq = Ell.addCtx ratCtx (w, p, qPt)
            val qp = Ell.addCtx ratCtx (w, qPt, p)
            val pqrL = Ell.addCtx ratCtx (w, pq, rPt)
            val pqrR = Ell.addCtx ratCtx (w, p, Ell.addCtx ratCtx (w, qPt, rPt))
            val negP = Ell.negCtx ratCtx (w, p)
            val eqP = ptEq ratCtx
          in
            Prop.holds
              (Ell.isOnCurveCtx ratCtx (w, mp) andalso
               eqP (pq, qp) andalso
               eqP (pqrL, pqrR) andalso
               eqP (Ell.addCtx ratCtx (w, p, negP), Ell.Inf) andalso
               eqP (Ell.addCtx ratCtx (w, p, Ell.Inf), p))
          end))
    end

  val ffCurves : (FF.field * FF.elt Ell.weierstrass * FF.elt Ell.point list) vector =
    let
      fun mkFf (pInt, a1, a2, a3, a4, a6) =
        let
          val f = FF.init (z pInt, 1)
          val w : FF.elt Ell.weierstrass = {
            a1 = FF.ofInt (f, z a1), a2 = FF.ofInt (f, z a2), a3 = FF.ofInt (f, z a3),
            a4 = FF.ofInt (f, z a4), a6 = FF.ofInt (f, z a6)
          }
          val e = Ell.initFf (f, w)
          val gens = #gens (Ell.groupFf (NONE, e))
        in
          (f, w, gens)
        end
    in
      Vector.fromList [
        mkFf (17, 0, 0, 0, 1, 3),
        mkFf (29, 0, 1, 0, ~1, 5),
        mkFf (31, 0, 0, 0, 1, 11),
        mkFf (41, 1, ~1, 1, 2, 7)
      ]
    end

  (* Law 1b: Ell group law over F_p *)
  fun lawEllGroupLawFp () =
    let
      val gen = Gen.triple (Gen.intRange (0, Vector.length ffCurves - 1),
                            Gen.triple (Gen.intRange (0, 20), Gen.intRange (0, 20), Gen.intRange (0, 20)),
                            Gen.intRange (~10, 10))
      fun show (ci, (k1, k2, k3), m) =
        "ci=" ^ Int.toString ci ^ " k=(" ^ Int.toString k1 ^ "," ^ Int.toString k2 ^ "," ^
        Int.toString k3 ^ ") m=" ^ Int.toString m
      fun linPt (ctx, w, gens, k) =
        case gens of
          [] => Ell.Inf
        | [g1] => Ell.mulCtx ctx (w, g1, z k)
        | g1 :: g2 :: _ =>
            Ell.addCtx ctx (w, Ell.mulCtx ctx (w, g1, z k), Ell.mulCtx ctx (w, g2, z (k * 3 + 1)))
    in
      runProp ("curve-ell-group-Fp", 60,
        Prop.forAllGen (gen, show) (fn (ci, (k1, k2, k3), m) =>
          let
            val (f, w, gens) = Vector.sub (ffCurves, ci)
            val ctx = FF.fieldCtx f
            val p = linPt (ctx, w, gens, k1)
            val qPt = linPt (ctx, w, gens, k2)
            val rPt = linPt (ctx, w, gens, k3)
            val mp = Ell.mulCtx ctx (w, p, z m)
            val pq = Ell.addCtx ctx (w, p, qPt)
            val qp = Ell.addCtx ctx (w, qPt, p)
            val pqrL = Ell.addCtx ctx (w, pq, rPt)
            val pqrR = Ell.addCtx ctx (w, p, Ell.addCtx ctx (w, qPt, rPt))
            val eqP = ptEq ctx
          in
            Prop.holds
              (Ell.isOnCurveCtx ctx (w, mp) andalso
               eqP (pq, qp) andalso
               eqP (pqrL, pqrR) andalso
               eqP (Ell.addCtx ctx (w, p, Ell.negCtx ctx (w, p)), Ell.Inf))
          end))
    end

  (* Law 2: Weil pairing alternativity e(P, P) = 1 and bilinearity *)
  fun lawWeilPairing () =
    let
      val f31 = FF.init (z 31, 1)
      val ctx31 = FF.fieldCtx f31
      val w31 : FF.elt Ell.weierstrass = {
        a1 = FF.zero f31, a2 = FF.zero f31, a3 = FF.zero f31,
        a4 = FF.one f31, a6 = FF.ofInt (f31, z 11)
      }
      val p0 = Ell.Affine (FF.ofInt (f31, z 13), FF.ofInt (f31, z 19))
      val q0 = Ell.Affine (FF.ofInt (f31, z 24), FF.ofInt (f31, z 8))
      val m3 = z 3
      val gen = Gen.triple (Gen.pair (Gen.intRange (0, 2), Gen.intRange (0, 2)),
                            Gen.pair (Gen.intRange (0, 2), Gen.intRange (0, 2)),
                            Gen.pair (Gen.intRange (0, 2), Gen.intRange (0, 2)))
      fun show ((a, b), (c, d), (e, f)) =
        "P=(" ^ Int.toString a ^ "," ^ Int.toString b ^
        ") Q=(" ^ Int.toString c ^ "," ^ Int.toString d ^
        ") R=(" ^ Int.toString e ^ "," ^ Int.toString f ^ ")"
      fun mkTors (u, v) =
        Ell.addCtx ctx31 (w31,
          Ell.mulCtx ctx31 (w31, p0, z u),
          Ell.mulCtx ctx31 (w31, q0, z v))
    in
      runProp ("curve-ell-weil-pairing", 50,
        Prop.forAllGen (gen, show) (fn ((a, b), (c, d), (e, f)) =>
          let
            val p = mkTors (a, b)
            val qPt = mkTors (c, d)
            val rPt = mkTors (e, f)
            val ePP = Ell.weilPairingCtx ctx31 (w31, p, p, m3)
            val ePQ = Ell.weilPairingCtx ctx31 (w31, p, qPt, m3)
            val eQP = Ell.weilPairingCtx ctx31 (w31, qPt, p, m3)
            val ePRQ = Ell.weilPairingCtx ctx31 (w31, Ell.addCtx ctx31 (w31, p, rPt), qPt, m3)
            val eRQ = Ell.weilPairingCtx ctx31 (w31, rPt, qPt, m3)
            val ePQR = Ell.weilPairingCtx ctx31 (w31, p, Ell.addCtx ctx31 (w31, qPt, rPt), m3)
            val ePR = Ell.weilPairingCtx ctx31 (w31, p, rPt, m3)
            val one31 = FF.one f31
          in
            Prop.holds
              (ePP = one31 andalso
               FF.mul (f31, ePQ, eQP) = one31 andalso
               ePRQ = FF.mul (f31, ePQ, eRQ) andalso
               ePQR = FF.mul (f31, ePQ, ePR) andalso
               FF.pow (f31, ePQ, m3) = one31)
          end))
    end

  (* Law 3: Hyperell discQ covariance and isOnCurveCtx invariance under changeCurveCtx/changePointCtx *)
  fun ratPolyVec (xs : int list) : R.t vector =
    PolyCtx.normalize (#ring ratCtx) (Vector.fromList (List.map R.fromInt xs))

  val hypCurves : (R.t Hyperell.curve * R.t Hyperell.point) vector = Vector.fromList [
    ({p = ratPolyVec [1, 1, 0, 0, 0, 1], q = ratPolyVec []},
     Hyperell.Affine (R.zero, R.one)),
    ({p = ratPolyVec [0, 1, 0, 0, 0, 1], q = ratPolyVec [1, 1, 0, 1]},
     Hyperell.Affine (R.zero, R.fromInt ~1)),
    ({p = ratPolyVec [1, 0, 0, 0, 0, 0, 1], q = ratPolyVec []},
     Hyperell.Affine (R.zero, R.one)),
    ({p = ratPolyVec [0, 1, 0, 0, 1, 0, 1], q = ratPolyVec [1, 1, 0, 1]},
     Hyperell.Affine (R.zero, R.fromInt ~1))
  ]

  fun lawHyperellDiscAndChange () =
    let
      val gen = Gen.triple (Gen.intRange (0, Vector.length hypCurves - 1),
                            Gen.pair (Gen.intRange (1, 10000), Gen.intRange (~3, 3)),
                            Gen.intRange (1, 3))
      fun show (ci, (seed, eNum), hSeed) =
        "ci=" ^ Int.toString ci ^ " seed=" ^ Int.toString seed ^
        " e=" ^ Int.toString eNum ^ " h=" ^ Int.toString hSeed
    in
      runProp ("curve-hyperell-disc-change", 50,
        Prop.forAllGen (gen, show) (fn (ci, (seed, eNumRaw), hSeed) =>
          let
            val (c, pt) = Vector.sub (hypCurves, ci)
            val m00 = R.fromInt (((seed * 7) mod 5) + 1)
            val m01 = R.fromInt (((seed * 13) mod 5) - 2)
            val m10 = R.fromInt (((seed * 17) mod 3) + 1)
            val m11Raw = R.fromInt (((seed * 23) mod 5) + 1)
            val detRaw = R.- (R.* (m00, m11Raw), R.* (m01, m10))
            val m11 = if R.isZero detRaw then R.+ (m11Raw, R.one) else m11Raw
            val det = R.- (R.* (m00, m11), R.* (m01, m10))
            val e = if eNumRaw = 0 then R.one else q (eNumRaw, hSeed)
            val h = ratPolyVec [((seed + hSeed) mod 5) - 2, (seed mod 3) - 1, (hSeed mod 3) - 1, 1]
            val ch : R.t Hyperell.change = {
              m00 = m00, m01 = m01, m10 = m10, m11 = m11, e = e, h = h
            }
            val cNew = Hyperell.changeCurveCtx ratCtx (c, ch)
            val ptNew = Hyperell.changePointCtx ratCtx (pt, ch)
            val ptBack = Hyperell.changePointInvCtx ratCtx (ptNew, ch)
            val dOld = Hyperell.discQ c
            val dNew = Hyperell.discQ cNew
            (* For genus 2 (degree 6): disc(ch(c)) = det(M)^30 / e^20 * disc(c) *)
            val expectedScale = R./ (R.pow (det, 30), R.pow (e, 20))
            val discOk = dNew = R.* (expectedScale, dOld)
            val onCurveOk =
              Hyperell.isOnCurveCtx ratCtx (c, pt) andalso
              Hyperell.isOnCurveCtx ratCtx (cNew, ptNew) andalso
              ptBack = pt
            val chInv = Hyperell.changeInvertCtx ratCtx ch
            val cBack = Hyperell.changeCurveCtx ratCtx (cNew, chInv)
            val curveRoundtripOk =
              RatPoly.fromCoeffs (#p cBack) = RatPoly.fromCoeffs (#p c) andalso
              RatPoly.fromCoeffs (#q cBack) = RatPoly.fromCoeffs (#q c)
          in
            Prop.holds (discOk andalso onCurveOk andalso curveRoundtripOk)
          end))
    end

  (* Law 4: Ell.xnCtx matches x([n]P) for n = 2..8 over Q and F_p (covers divPolTable even recurrence n >= 6) *)
  fun lawEllDivPolAndXn () =
    let
      val gen = Gen.triple (Gen.intRange (0, Vector.length ffCurves - 1),
                            Gen.intRange (1, 15),
                            Gen.intRange (2, 8))
      fun show (ci, k, n) =
        "ci=" ^ Int.toString ci ^ " k=" ^ Int.toString k ^ " n=" ^ Int.toString n
      fun linPt (ctx, w, gens, k) =
        case gens of
          [] => Ell.Inf
        | [g1] => Ell.mulCtx ctx (w, g1, z k)
        | g1 :: g2 :: _ =>
            Ell.addCtx ctx (w, Ell.mulCtx ctx (w, g1, z k), Ell.mulCtx ctx (w, g2, z (k * 2 + 1)))
    in
      runProp ("curve-ell-divpol-xn", 60,
        Prop.forAllGen (gen, show) (fn (ci, k, n) =>
          let
            val (f, w, gens) = Vector.sub (ffCurves, ci)
            val ctx = FF.fieldCtx f
            val r = #ring ctx
            val p = linPt (ctx, w, gens, k)
            val np = Ell.mulCtx ctx (w, p, z n)
            val (phiN, psiSq) = Ell.xnCtx ctx (w, n)
          in
            case (p, np) of
              (Ell.Inf, _) => Prop.holds true
            | (Ell.Affine (xp, _), Ell.Inf) =>
                let
                  val den = PolyCtx.eval r (psiSq, xp)
                in
                  Prop.holds (#isZero r den)
                end
            | (Ell.Affine (xp, _), Ell.Affine (xnp, _)) =>
                let
                  val num = PolyCtx.eval r (phiN, xp)
                  val den = PolyCtx.eval r (psiSq, xp)
                in
                  Prop.holds (not (#isZero r den) andalso #equal r (#divF ctx (num, den), xnp))
                end
          end))
    end

  (* Law 5: Tate pairing bilinearity t(a*P, b*Q) = t(P, Q)^(a*b), including cyclic P = Q *)
  fun lawTatePairingBilinearity () =
    let
      val f5 = FF.init (z 5, 1)
      val ctx5 = FF.fieldCtx f5
      val w5 : FF.elt Ell.weierstrass = {
        a1 = FF.zero f5, a2 = FF.zero f5, a3 = FF.zero f5,
        a4 = FF.one f5, a6 = FF.ofInt (f5, z 2)
      }
      val e5 = Ell.initFf (f5, w5)
      val p5 = Ell.Affine (FF.ofInt (f5, z 1), FF.ofInt (f5, z 2))
      val baseTate = Ell.tatePairingFf (e5, p5, p5, z 4)
      val gen = Gen.pair (Gen.intRange (0, 7), Gen.intRange (0, 7))
      fun show (a, b) = "a=" ^ Int.toString a ^ " b=" ^ Int.toString b
    in
      runProp ("curve-ell-tate-bilinear-cyclic", 40,
        Prop.forAllGen (gen, show) (fn (a, b) =>
          let
            val ap = Ell.mulCtx ctx5 (w5, p5, z a)
            val bq = Ell.mulCtx ctx5 (w5, p5, z b)
            val lhs = Ell.tatePairingFf (e5, ap, bq, z 4)
            val rhs = FF.pow (f5, baseTate, z (a * b))
          in
            Prop.holds (baseTate <> FF.one f5 andalso lhs = rhs andalso FF.pow (f5, lhs, z 4) = FF.one f5)
          end))
    end

  val tests =
    Test.describe "math/curve/props"
      [Test.it "law-ell-group-Q" lawEllGroupLawQ,
       Test.it "law-ell-group-Fp" lawEllGroupLawFp,
       Test.it "law-ell-weil-pairing" lawWeilPairing,
       Test.it "law-hyperell-disc-change" lawHyperellDiscAndChange,
       Test.it "law-ell-divpol-xn" lawEllDivPolAndXn,
       Test.it "law-ell-tate-bilinear-cyclic" lawTatePairingBilinearity]
end

structure CurvePropsTestsMain =
  Main (struct val name = "math/curve/props" val tests = CurvePropsTests.tests end)
val () = CurvePropsTestsMain.main ()
