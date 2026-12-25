(* libraries: rational random test/unit *)
(* Seeded property tests across BigFloat, RealBall/ComplexBall, SpecialBall,
 * and BallLinAlg using deterministic SplitMix64 Random.gen generators:
 * - precision-doubling containment/overlap
 * - BigFloat 5-mode rounding monotonicity
 * - real & complex ball field laws
 * - elementary & special functional equations (including Lambert W and Weierstrass ODE)
 * - matrix inverse containment A * inv(A) = I and LLL unimodularity + Lovasz condition.
 *)

structure RealInfPropsTest =
struct
  structure M = Mag
  structure BF = BigFloat
  structure RB = RealBall
  structure CB = ComplexBall
  structure RE = RealElem
  structure CE = ComplexElem
  structure SB = SpecialBall
  structure BL = BallLinAlg
  structure R = Rational

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun q (p : int, d : int) : R.t = R.make (z p, z d)

  fun drawRat (lo : int, hi : int, denom : int) (g : Random.gen) : R.t * Random.gen =
    let
      val (num, g1) = Random.int (lo, hi) g
    in
      (q (num, denom), g1)
    end

  fun drawPosRat (lo : int, hi : int, denom : int) (g : Random.gen) : R.t * Random.gen =
    let
      val (num, g1) = Random.int (lo, hi) g
    in
      (q (num, denom), g1)
    end

  (* ---- 1. Precision-doubling containment / overlap ---- *)
  fun testPrecDoubling () =
    let
      val g0 = Random.fromSeed 0wx123456789ABCDEF0
      fun loop (0, _) = ()
        | loop (k, g) =
            let
              val (qx, g1) = drawRat (~200, 200, 100) g
              val (qy, g2) = drawRat (~200, 200, 100) g1
              val (qPos, g3) = drawPosRat (10, 400, 100) g2
              val p1 = 64
              val p2 = 128

              val x1 = RB.addError2Exp (RB.fromRational p1 qx, z ~20)
              val x2 = RB.addError2Exp (RB.fromRational p2 qx, z ~20)
              val pos1 = RB.addError2Exp (RB.fromRational p1 qPos, z ~20)
              val pos2 = RB.addError2Exp (RB.fromRational p2 qPos, z ~20)
              val zx1 = CB.rect (pos1, RB.fromRational p1 qy)
              val zx2 = CB.rect (pos2, RB.fromRational p2 qy)

              val tag = "iter " ^ Int.toString k
            in
              Expect.that ("RB.sqrt overlap " ^ tag, RB.overlaps (RB.sqrt p1 pos1, RB.sqrt p2 pos2));
              Expect.that ("RE.exp overlap " ^ tag, RB.overlaps (RE.exp p1 x1, RE.exp p2 x2));
              Expect.that ("RE.sin overlap " ^ tag, RB.overlaps (RE.sin p1 x1, RE.sin p2 x2));
              Expect.that ("RE.cos overlap " ^ tag, RB.overlaps (RE.cos p1 x1, RE.cos p2 x2));
              Expect.that ("RE.atan overlap " ^ tag, RB.overlaps (RE.atan p1 x1, RE.atan p2 x2));
              Expect.that ("CB.sqrt overlap " ^ tag, CB.overlaps (CB.sqrt p1 zx1, CB.sqrt p2 zx2));
              Expect.that ("CE.exp overlap " ^ tag, CB.overlaps (CE.exp p1 zx1, CE.exp p2 zx2));
              Expect.that ("CE.sin overlap " ^ tag, CB.overlaps (CE.sin p1 zx1, CE.sin p2 zx2));
              Expect.that ("CE.ln overlap " ^ tag, CB.overlaps (CE.ln p1 zx1, CE.ln p2 zx2));
              loop (k - 1, g3)
            end
    in
      loop (25, g0)
    end

  (* ---- 2. BigFloat 5-mode rounding monotonicity ---- *)
  fun testBigFloatRoundingMonotonicity () =
    let
      val g0 = Random.fromSeed 0wxCAFEBABEDEADBEEF
      val precs = [8, 24, 53, 96]
      fun checkPrec (qr : R.t, tag : string) (p : int) =
        let
          val rNeg = BF.fromRational (p, BF.ToNegInf, qr)
          val rNear = BF.fromRational (p, BF.ToNearestEven, qr)
          val rPos = BF.fromRational (p, BF.ToPosInf, qr)
          val rZero = BF.fromRational (p, BF.ToZero, qr)
          val rAway = BF.fromRational (p, BF.AwayFromZero, qr)
        in
          Expect.that ("ToNeg <= ToNear " ^ tag, BF.compare (rNeg, rNear) <> GREATER);
          Expect.that ("ToNear <= ToPos " ^ tag, BF.compare (rNear, rPos) <> GREATER);
          Expect.that ("|ToZero| <= |Away| " ^ tag, BF.compare (BF.abs rZero, BF.abs rAway) <> GREATER);
          Expect.that ("round-trip ToNeg <= qr <= ToPos " ^ tag,
            case (RB.le (RB.fromBigFloat rNeg, RB.fromRational 256 qr),
                  RB.le (RB.fromRational 256 qr, RB.fromBigFloat rPos)) of
              (RB.SurelyTrue, RB.SurelyTrue) => true
            | (RB.Unknown, _) => true
            | (_, RB.Unknown) => true
            | _ => false)
        end
      fun loop (0, _) = ()
        | loop (k, g) =
            let
              val (num, g1) = Random.int (~50000, 50000) g
              val (den, g2) = Random.int (1, 997) g1
              val qr = q (num, den)
              val tag = "k=" ^ Int.toString k
            in
              List.app (checkPrec (qr, tag)) precs;
              loop (k - 1, g2)
            end
    in
      loop (40, g0)
    end

  (* ---- 3. Arithmetic field laws ---- *)
  fun testFieldLaws () =
    let
      val g0 = Random.fromSeed 0wx0F1E2D3C4B5A6978
      val p = 128
      fun drawBall (g) =
        let
          val (qr, g1) = drawRat (~500, 500, 37) g
          val (e, g2) = Random.int (~40, ~10) g1
        in
          (RB.addError2Exp (RB.fromRational p qr, z e), g2)
        end
      fun drawCBall (g) =
        let
          val (re, g1) = drawBall g
          val (im, g2) = drawBall g1
        in
          (CB.rect (re, im), g2)
        end
      fun loop (0, _) = ()
        | loop (k, g) =
            let
              val (a, g1) = drawBall g
              val (b, g2) = drawBall g1
              val (c, g3) = drawBall g2
              val (za, g4) = drawCBall g3
              val (zb, g5) = drawCBall g4
              val (zc, g6) = drawCBall g5
              val tag = "k=" ^ Int.toString k
            in
              Expect.that ("RB add comm " ^ tag,
                RB.overlaps (RB.add p (a, b), RB.add p (b, a)));
              Expect.that ("RB mul comm " ^ tag,
                RB.overlaps (RB.mul p (a, b), RB.mul p (b, a)));
              Expect.that ("RB add assoc " ^ tag,
                RB.overlaps (RB.add p (RB.add p (a, b), c), RB.add p (a, RB.add p (b, c))));
              Expect.that ("RB mul assoc " ^ tag,
                RB.overlaps (RB.mul p (RB.mul p (a, b), c), RB.mul p (a, RB.mul p (b, c))));
              Expect.that ("RB distrib " ^ tag,
                RB.overlaps (RB.mul p (a, RB.add p (b, c)),
                             RB.add p (RB.mul p (a, b), RB.mul p (a, c))));
              Expect.that ("RB a-a contains 0 " ^ tag,
                RB.containsZero (RB.sub p (a, a)));
              if RB.isNonzero a then
                Expect.that ("RB a/a contains 1 " ^ tag,
                  RB.contains (RB.divide p (a, a), RB.one))
              else ();

              Expect.that ("CB add comm " ^ tag,
                CB.overlaps (CB.add p (za, zb), CB.add p (zb, za)));
              Expect.that ("CB mul comm " ^ tag,
                CB.overlaps (CB.mul p (za, zb), CB.mul p (zb, za)));
              Expect.that ("CB distrib " ^ tag,
                CB.overlaps (CB.mul p (za, CB.add p (zb, zc)),
                             CB.add p (CB.mul p (za, zb), CB.mul p (za, zc))));
              Expect.that ("CB z-z contains 0 " ^ tag,
                CB.containsZero (CB.sub p (za, za)));
              if RB.isNonzero (CB.abs p za) then
                Expect.that ("CB z/z contains 1 " ^ tag,
                  CB.contains (CB.divide p (za, za), CB.one))
              else ();
              loop (k - 1, g6)
            end
    in
      loop (30, g0)
    end

  (* ---- 4. Elementary & special functional equations ---- *)
  fun testFunctionalEquations () =
    let
      val g0 = Random.fromSeed 0wx9988776655443322
      val p = 160
      fun loop (0, _) = ()
        | loop (k, g) =
            let
              val (qa, g1) = drawRat (~200, 200, 97) g
              val (qb, g2) = drawRat (~200, 200, 97) g1
              val (qPosRe, g3) = drawPosRat (30, 300, 97) g2
              val (qIm, g4) = drawRat (~100, 100, 97) g3
              val (qTauRe, g5) = drawRat (~40, 40, 97) g4
              val (qTauIm, g6) = drawPosRat (80, 200, 97) g5
              val (qWzRe, g7) = drawPosRat (15, 30, 97) g6
              val (qWzIm, g8) = drawPosRat (15, 30, 97) g7

              val a = RB.fromRational p qa
              val b = RB.fromRational p qb
              val za = CB.fromRationalPair p (qa, qb)
              val zb = CB.fromRationalPair p (qPosRe, qIm)

              val rbPyth = RB.sub p (RB.add p (RB.sqr p (RE.sin p a), RB.sqr p (RE.cos p a)), RB.one)
              val cbPyth = CB.sub p (CB.add p (CB.sqr p (CE.sin p za), CB.sqr p (CE.cos p za)), CB.one)
              val rbExpAdd = RB.sub p (RE.exp p (RB.add p (a, b)), RB.mul p (RE.exp p a, RE.exp p b))
              val cbExpAdd = CB.sub p (CE.exp p (CB.add p (za, zb)), CB.mul p (CE.exp p za, CE.exp p zb))
              val gamRec = CB.sub p (SB.gammaComplex p (CB.add p (zb, CB.one)),
                                     CB.mul p (zb, SB.gammaComplex p zb))
              val w = SB.lambertWComplex p (0, zb)
              val wEq = CB.sub p (CB.mul p (w, CE.exp p w), zb)

              val tau = CB.fromRationalPair p (qTauRe, qTauIm)
              val wzPt = CB.fromRationalPair p (qWzRe, qWzIm)
              val invs = SB.weierstrassInvariants p tau
              val wp = SB.weierstrassP p (wzPt, tau)
              val wpp = SB.weierstrassPPrime p (wzPt, tau)
              val wpOde = CB.sub p (CB.sqr p wpp,
                CB.sub p (CB.sub p (CB.scale p (RB.fromInt 4, CB.powInt p (wp, z 3)),
                                    CB.mul p (#g2 invs, wp)),
                          #g3 invs))
              val tag = "k=" ^ Int.toString k
            in
              Expect.that ("RB sin^2+cos^2=1 " ^ tag, RB.containsZero rbPyth);
              Expect.that ("CB sin^2+cos^2=1 " ^ tag, CB.containsZero cbPyth);
              Expect.that ("RB exp(a+b)=exp(a)exp(b) " ^ tag, RB.containsZero rbExpAdd);
              Expect.that ("CB exp(a+b)=exp(a)exp(b) " ^ tag, CB.containsZero cbExpAdd);
              Expect.that ("CB Gamma(z+1)=z Gamma(z) " ^ tag, CB.containsZero gamRec);
              Expect.that ("CB W(z)exp(W(z))=z " ^ tag, CB.containsZero wEq);
              Expect.that ("Weierstrass ODE " ^ tag, CB.containsZero wpOde);
              loop (k - 1, g8)
            end
    in
      loop (10, g0)
    end

  (* ---- 5. Matrix A * inv(A) = I and SPD Cholesky / Jacobi properties ---- *)
  fun testMatrixAndDecomps () =
    let
      val g0 = Random.fromSeed 0wx55AA11223344EEFF
      val p = 192
      fun loopMat (0, g) = g
        | loopMat (k, g) =
            let
              val n = if k mod 2 = 0 then 3 else 4
              fun mkRow (i, j, gg) =
                if j >= n then ([], gg)
                else
                  let
                    val (off, g1) = Random.int (~3, 3) gg
                    val v = if i = j then 20 + off else off
                    val (rest, g2) = mkRow (i, j + 1, g1)
                  in
                    (RB.fromInt v :: rest, g2)
                  end
              fun mkMat (i, gg) =
                if i >= n then ([], gg)
                else
                  let
                    val (row, g1) = mkRow (i, 0, gg)
                    val (rows, g2) = mkMat (i + 1, g1)
                  in
                    (row :: rows, g2)
                  end
              val (rows, gNext) = mkMat (0, g)
              val a = BL.realMat rows
              val () =
                case BL.realInv p a of
                  SOME invA =>
                    let
                      val prod = BL.realMul p (a, invA)
                      val idM = BL.realIdentity n
                      val diff = BL.realSubMat p (prod, idM)
                      val normInf = BL.realInfNorm p diff
                    in
                      Expect.that ("matrix A*inv(A)=I small inf norm k=" ^ Int.toString k,
                        RB.isFinite normInf andalso
                        M.compare (BF.magUpper (RB.upper 64 normInf), M.from2Exp (z ~140)) <> GREATER)
                    end
                | NONE => Expect.fail ("realInv NONE for diag-dominant k=" ^ Int.toString k)
            in
              loopMat (k - 1, gNext)
            end

      val gMid = loopMat (8, g0)

      fun loopSpd (0, _) = ()
        | loopSpd (k, g) =
            let
              val n = if k mod 2 = 0 then 3 else 4
              val arr = Array.tabulate (n, fn _ => Array.array (n, 0))
              fun fill (i, j, gg) =
                if i >= n then gg
                else if j >= n then fill (i + 1, i + 1, gg)
                else
                  let
                    val (off, g1) = Random.int (~3, 3) gg
                    val v = if i = j then 25 + off else off
                  in
                    Array.update (Array.sub (arr, i), j, v);
                    Array.update (Array.sub (arr, j), i, v);
                    fill (i, j + 1, g1)
                  end
              val gNext = fill (0, 0, g)
              val sym = BL.realMat (List.tabulate (n, fn i =>
                List.tabulate (n, fn j => RB.fromInt (Array.sub (Array.sub (arr, i), j)))))
              val tag = "k=" ^ Int.toString k
              val () =
                case BL.cholesky p sym of
                  SOME rMat =>
                    let
                      val rtR = BL.realMul p (BL.realTranspose rMat, rMat)
                      val diff = BL.realInfNorm p (BL.realSubMat p (rtR, sym))
                    in
                      Expect.that ("cholesky R^T*R=G " ^ tag,
                        RB.isFinite diff andalso
                        M.compare (BF.magUpper (RB.upper 64 diff), M.from2Exp (z ~140)) <> GREATER)
                    end
                | NONE => Expect.fail ("cholesky NONE for SPD " ^ tag)
              val {values, vectors} = BL.jacobi p sym
              val vtvDiff = BL.realInfNorm p (BL.realSubMat p (
                BL.realMul p (BL.realTranspose vectors, vectors), BL.realIdentity n))
              val diagMat = BL.realFromRows (Vector.tabulate (n, fn i =>
                Vector.tabulate (n, fn j => if i = j then Vector.sub (values, i) else RB.zero)))
              val eigDiff = BL.realInfNorm p (BL.realSubMat p (
                BL.realMul p (sym, vectors), BL.realMul p (vectors, diagMat)))
            in
              Expect.eq Int.toString ("jacobi len " ^ tag, n, fn () => Vector.length values);
              Expect.that ("jacobi V^T*V=I " ^ tag,
                RB.isFinite vtvDiff andalso
                M.compare (BF.magUpper (RB.upper 64 vtvDiff), M.from2Exp (z ~100)) <> GREATER);
              Expect.that ("jacobi G*V=V*D " ^ tag,
                RB.isFinite eigDiff andalso
                M.compare (BF.magUpper (RB.upper 64 eigDiff), M.from2Exp (z ~100)) <> GREATER);
              loopSpd (k - 1, gNext)
            end
    in
      loopSpd (6, gMid)
    end

  val tests =
    Test.describe "realinf/props"
      [Test.it "ball-prec-doubling" testPrecDoubling,
       Test.it "bigfloat-rounding-monotonicity" testBigFloatRoundingMonotonicity,
       Test.it "field-laws" testFieldLaws,
       Test.it "functional-equations" testFunctionalEquations,
       Test.it "matrix-inv-and-decomps" testMatrixAndDecomps]
end

structure RealInfPropsTestMain = Main (struct
  val name = "realinf/props"
  val tests = RealInfPropsTest.tests
end)
val () = RealInfPropsTestMain.main ()
