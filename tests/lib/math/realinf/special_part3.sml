(* libraries: rational test/unit *)
(* Black-box tests for SpecialBall Part 3 (M9):
 * Orthogonal polynomials, hypergeometric functions, elliptic integrals,
 * Carlson symmetric forms, Jacobi theta, Weierstrass elliptic functions,
 * and Lambert W.
 *)

structure SpecialPart3Test =
struct
  structure R = Rational
  structure RB = RealBall
  structure CB = ComplexBall
  structure RC = RealConst
  structure RE = RealElem
  structure CE = ComplexElem
  structure SB = SpecialBall

  val P = 256

  fun qFrac (n, d) =
    R.make (IntInf.fromInt n, IntInf.fromInt d)

  fun rbFromDec (p, s) =
    case RB.fromString p s of
      SOME x => x
    | NONE => (Expect.fail ("RB.fromString failed: " ^ s); RB.indeterminate)

  fun cbFromDec (p, sr, si) =
    CB.rect (rbFromDec (p, sr), rbFromDec (p, si))

  fun cbFromParts (re, im) = CB.rect (re, im)

  fun rbInterval (lo, hi) = RB.fromInterval P (RB.lower P lo, RB.upper P hi)

  fun cbScaleRat (z, q) = CB.scale P (RB.fromRational P q, z)

  fun magLe (a, b) = Mag.compare (a, b) <> GREATER

  fun assertRbEncloses (label, actual, expectedStr) =
    let
      val expBall = RB.addError2Exp (rbFromDec (P, expectedStr), IntInf.fromInt ~140)
    in
      Expect.that (label ^ " finite", RB.isFinite actual);
      Expect.that (label ^ " overlaps golden", RB.overlaps (actual, expBall));
      Expect.that (label ^ " tight radius",
        magLe (RB.rad actual, Mag.from2Exp (IntInf.fromInt ~180)))
    end

  fun assertCbEncloses (label, actual, expReStr, expImStr) =
    let
      val expBall = CB.addError2Exp (cbFromDec (P, expReStr, expImStr), IntInf.fromInt ~140)
    in
      Expect.that (label ^ " finite", CB.isFinite actual);
      Expect.that (label ^ " overlaps golden", CB.overlaps (actual, expBall));
      Expect.that (label ^ " tight re radius",
        magLe (RB.rad (CB.re actual), Mag.from2Exp (IntInf.fromInt ~170)));
      Expect.that (label ^ " tight im radius",
        magLe (RB.rad (CB.im actual), Mag.from2Exp (IntInf.fromInt ~170)))
    end

  fun assertCbRelMatch (label, minAcc, actual, expReStr, expImStr) =
    let
      val expBall = CB.addError2Exp (cbFromDec (384, expReStr, expImStr), IntInf.fromInt ~420)
    in
      Expect.that (label ^ " finite", CB.isFinite actual);
      Expect.that (label ^ " rel acc (got " ^ Int.toString (CB.relAccuracyBits actual) ^ ")",
        CB.relAccuracyBits actual >= minAcc);
      Expect.that (label ^ " overlaps golden", CB.overlaps (actual, expBall))
    end

  fun assertRbZero (label, actual, tolExp) =
    let
      val tol = Mag.from2Exp (IntInf.fromInt tolExp)
    in
      Expect.that (label ^ " finite", RB.isFinite actual);
      Expect.that (label ^ " contains zero", RB.containsZero actual);
      Expect.that (label ^ " tight zero", magLe (RB.rad actual, tol))
    end

  fun assertCbZero (label, actual, tolExp) =
    let
      val tol = Mag.from2Exp (IntInf.fromInt tolExp)
    in
      Expect.that (label ^ " finite", CB.isFinite actual);
      Expect.that (label ^ " contains zero", CB.containsZero actual);
      Expect.that (label ^ " tight re zero", magLe (RB.rad (CB.re actual), tol));
      Expect.that (label ^ " tight im zero", magLe (RB.rad (CB.im actual), tol))
    end

  fun testOrthoAndHypergeom () =
    let
      val x = RB.fromRational P (qFrac (3, 8))
      val mx = RB.neg x
      val two = RB.fromInt 2
      val one = RB.one

      (* Chebyshev T & U *)
      val t1000 = SB.chebyshevT P (1000, x)
      val t4 = SB.chebyshevT P (4, x)
      val t5 = SB.chebyshevT P (5, x)
      val t6 = SB.chebyshevT P (6, x)
      val chebRec = RB.sub P (t6, RB.sub P (RB.mul P (RB.mul P (two, x), t5), t4))
      val u7 = SB.chebyshevU P (7, x)
      val pell = RB.sub P (RB.add P (RB.mul P (RB.sub P (one, RB.sqr P x), RB.sqr P (SB.chebyshevU P (4, x))),
                                     RB.sqr P t5),
                         one)

      (* Legendre P & Q *)
      val p5 = SB.legendreP P (5, x)
      val q4 = SB.legendreQ P (4, x)
      val q0Half = SB.legendreQ P (0, RB.fromRational P (qFrac (1, 2)))
      val q0Ref = RB.mul P (RB.fromRational P (qFrac (1, 2)), RE.ln P (RB.fromInt 3))
      val qOut = SB.legendreQ P (2, RB.fromRational P (qFrac (3, 2)))

      (* Hermite, Laguerre, Jacobi, Gegenbauer *)
      val h6 = SB.hermiteH P (6, x)
      val h5 = SB.hermiteH P (5, x)
      val h7 = SB.hermiteH P (7, x)
      val hermRec = RB.sub P (h7, RB.sub P (RB.mul P (RB.mul P (two, x), h6),
                                            RB.mul P (RB.fromInt 12, h5)))
      val half = RB.fromRational P (qFrac (1, 2))
      val q5_4 = RB.fromRational P (qFrac (5, 4))
      val q3_2 = RB.fromRational P (qFrac (3, 2))
      val lag4 = SB.laguerreL P (4, half, x)
      val jac4 = SB.jacobiP P (4, half, q5_4, x)
      val jac4Sym = SB.jacobiP P (4, q5_4, half, mx)
      val geg5 = SB.gegenbauerC P (5, q3_2, x)

      (* Hypergeometric 0F1, 1F1, 2F1, pFq *)
      val z0 = cbFromParts (RB.fromRational P (qFrac (~3, 4)), RB.fromRational P (qFrac (1, 2)))
      val a0 = cbFromParts (RB.fromRational P (qFrac (3, 2)), RB.fromRational P (qFrac (1, 4)))
      val h0f1 = SB.hypergeom0F1 P (a0, z0)
      val cosCheck = CB.sub P (SB.hypergeom0F1 P (CB.fromRealBall half,
                                                  CB.neg (cbScaleRat (CB.fromRealBall (RB.sqr P x), qFrac (1, 4)))),
                               CB.fromRealBall (RE.cos P x))

      val a1 = cbFromParts (half, RB.fromRational P (qFrac (1, 4)))
      val b1 = cbFromParts (RB.fromRational P (qFrac (7, 4)), RB.fromRational P (qFrac (~1, 8)))
      val z1 = cbFromParts (q3_2, half)
      val h1f1 = SB.hypergeom1F1 P (a1, b1, z1)
      val kummer = CB.sub P (h1f1, CB.mul P (CE.exp P z1, SB.hypergeom1F1 P (CB.sub P (b1, a1), b1, CB.neg z1)))

      val zIn = cbFromParts (RB.fromRational P (qFrac (2, 5)), RB.fromRational P (qFrac (3, 10)))
      val h2In = SB.hypergeom2F1 P (CB.fromRealBall half, CB.fromRealBall (RB.fromRational P (qFrac (3, 4))),
                                    CB.fromRealBall q3_2, zIn)

      val aOut = cbFromParts (RB.fromRational P (qFrac (1, 4)), RB.fromRational P (qFrac (1, 10)))
      val bOut = cbFromParts (RB.fromRational P (qFrac (3, 4)), RB.fromRational P (qFrac (~1, 5)))
      val cOut = cbFromParts (q3_2, RB.fromRational P (qFrac (3, 10)))
      val zOut = cbFromParts (RB.fromRational P (qFrac (~5, 2)), RB.fromRational P (qFrac (6, 5)))
      val h2Out = SB.hypergeom2F1 P (aOut, bOut, cOut, zOut)

      val zSym = cbFromParts (half, RB.fromRational P (qFrac (17, 20)))
      val h2Sym = SB.hypergeom2F1 P (CB.fromRealBall half, CB.fromRealBall half, CB.fromRealBall q3_2, zSym)

      val cInt = CB.fromRealBall (RB.fromRational P (qFrac (9, 4)))
      val zInt = cbFromParts (RB.fromRational P (qFrac (~3, 2)), half)
      val h2Int = SB.hypergeom2F1 P (CB.fromRealBall half, CB.fromRealBall q3_2, cInt, zInt)

      (* 2F1 at disk corners z = 0.5 +/- 0.36i *)
      val zCorner1 = cbFromParts (half, RB.fromRational P (qFrac (9, 25)))
      val h2Corner1 = SB.hypergeom2F1 P
        (CB.fromRealBall half, CB.fromRealBall (RB.fromRational P (qFrac (3, 4))),
         CB.fromRealBall q3_2, zCorner1)
      val zCorner2 = cbFromParts (half, RB.fromRational P (qFrac (~9, 25)))
      val h2Corner2 = SB.hypergeom2F1 P
        (CB.fromRealBall (RB.fromRational P (qFrac (1, 3))),
         CB.fromRealBall (RB.fromRational P (qFrac (2, 3))),
         CB.fromRealBall q5_4, zCorner2)

      val h2Asin = CB.sub P (CB.mul P (CB.fromRealBall x,
                                       SB.hypergeom2F1 P (CB.fromRealBall half, CB.fromRealBall half,
                                                          CB.fromRealBall q3_2, CB.fromRealBall (RB.sqr P x))),
                             CB.fromRealBall (RE.asin P x))

      (* 2F1 branch-cut crossing on [1, +inf) *)
      val cutBall = CB.rect (rbInterval (RB.fromInt 2, RB.fromInt 3),
                             rbInterval (RB.fromRational P (qFrac (~1, 10)),
                                         RB.fromRational P (qFrac (1, 10))))
      val h2Cut = SB.hypergeom2F1 P (CB.fromRealBall half, CB.fromRealBall half, CB.fromRealBall q3_2, cutBall)
      val h2Above = SB.hypergeom2F1 P (CB.fromRealBall half, CB.fromRealBall half, CB.fromRealBall q3_2,
                                       cbFromParts (RB.fromRational P (qFrac (5, 2)),
                                                    RB.fromRational P (qFrac (1, 100))))
      val h2Below = SB.hypergeom2F1 P (CB.fromRealBall half, CB.fromRealBall half, CB.fromRealBall q3_2,
                                       cbFromParts (RB.fromRational P (qFrac (5, 2)),
                                                    RB.fromRational P (qFrac (~1, 100))))

      (* hypergeomPFQ: 3F2([0.5, 0.75, 1.25], [1.5, 2.25], 0.25 + 0.125i) *)
      val pfq = SB.hypergeomPFQ P
        ([CB.fromRealBall half,
          CB.fromRealBall (RB.fromRational P (qFrac (3, 4))),
          CB.fromRealBall q5_4],
         [CB.fromRealBall q3_2,
          CB.fromRealBall (RB.fromRational P (qFrac (9, 4)))],
         cbFromParts (RB.fromRational P (qFrac (1, 4)), RB.fromRational P (qFrac (1, 8))))
    in
      assertRbEncloses ("chebyshevT 1000", t1000, "0.433457188612933756686942521111939323326074794");
      assertRbZero ("chebyshevT rec", chebRec, ~200);
      assertRbEncloses ("chebyshevU 7", u7, "-0.07159423828125");
      assertRbZero ("chebyshev Pell identity", pell, ~200);
      assertRbEncloses ("legendreP 5", p5, "0.300098419189453125");
      Expect.that ("legendreP 5 at 1 = 1", RB.contains (SB.legendreP P (5, one), one));
      assertRbEncloses ("legendreQ 4", q4, "0.602711448268039997016482934327668805522785956");
      assertRbZero ("legendreQ 0 at 1/2", RB.sub P (q0Half, q0Ref), ~200);
      Expect.that ("legendreQ outside (-1,1) indeterminate", not (RB.isFinite qOut));
      assertRbEncloses ("hermiteH 6", h6, "-28.064208984375");
      assertRbZero ("hermiteH rec", hermRec, ~200);
      assertRbEncloses ("laguerreL 4", lag4, "0.514984130859375");
      assertRbEncloses ("jacobiP 4", jac4, "0.030136965215206146240234375");
      assertRbZero ("jacobiP symmetry", RB.sub P (jac4, jac4Sym), ~200);
      assertRbEncloses ("gegenbauerC 5", geg5, "1.411434173583984375");
      assertCbEncloses ("hypergeom0F1", h0f1,
        "0.585540834563733597252164829328758041012030987",
        "0.307652312023993654766453797239122196902538382");
      assertCbZero ("0F1(1/2, -x^2/4) = cos x", cosCheck, ~200);
      assertCbEncloses ("hypergeom1F1", h1f1,
        "1.32788034148997666567080903226415020129638107",
        "0.691931358965235841561580045224391352282557488");
      assertCbZero ("1F1 Kummer transformation", kummer, ~180);
      assertCbEncloses ("hypergeom2F1 inside", h2In,
        "1.10018343162175549671566994726879619406035506",
        "0.117779042896827275787469257727836081294198413");
      assertCbEncloses ("hypergeom2F1 outside", h2Out,
        "0.807635565507614200377905046265787158105571845",
        "0.0499957922636035096909358752535027857345375767");
      assertCbEncloses ("hypergeom2F1 near e^(i*pi/3)", h2Sym,
        "1.01170698367489473874720907909925526882353737",
        "0.175877601289399543061587607616209486543430481");
      assertCbEncloses ("hypergeom2F1 intdiff", h2Int,
        "0.712460103249656264260669310919865240553105781",
        "0.0543659538029950136464347417835246764231549415");
      assertCbEncloses ("hypergeom2F1 corner 0.5+0.36i", h2Corner1,
        "1.12179021785313733960555394230193029796489666260256826713984",
        "0.159064293137726297018198529507888298294327401002221876076561");
      assertCbEncloses ("hypergeom2F1 corner 0.5-0.36i", h2Corner2,
        "1.08721910017251149383318266990950322410356353318986658361445",
        "-0.109835956283413469053277614505635721558254834923601570791819");
      assertCbZero ("2F1 asin identity", h2Asin, ~200);
      Expect.that ("2F1 cut ball encloses upper edge", CB.overlaps (h2Cut, h2Above));
      Expect.that ("2F1 cut ball encloses lower edge", CB.overlaps (h2Cut, h2Below));
      assertCbEncloses ("hypergeomPFQ 3F2", pfq,
        "1.03714661000310952427026717744585523548203085",
        "0.0211597631057147428894913566653891724431971473");

      (* Regressions: 1F1 large-|z| DLMF 13.2.42 + real fallback, Chebyshev Int.minInt *)
      let
        val h1f1Asymp = SB.hypergeom1F1 128
          (cbFromParts (RB.fromRational 128 (qFrac (1, 2)), RB.one),
           cbFromParts (RB.fromRational 128 (qFrac (3, 2)), RB.fromRational 128 (qFrac (~1, 2))),
           cbFromParts (RB.fromInt 10, RB.fromInt 300))
        val h1f1Real250 = SB.hypergeom1F1 128
          (CB.fromRealBall (RB.fromRational 128 (qFrac (1, 2))),
           CB.fromRealBall (RB.fromRational 128 (qFrac (3, 2))),
           CB.fromInt 250)
      in
        assertCbRelMatch ("hypergeom1F1 large complex z", 100, h1f1Asymp,
          "11.034606995435258560563393638794972853040948842894093354057294438558315372102146584949554044881725504075955071504417696708455605926805122968",
          "0.76248375078704069225249130714419695898118084162534827680368027659916294735279648569225104539636892559341021866848859352913038928725115775816");
        assertCbRelMatch ("hypergeom1F1 large real z=250", 100, h1f1Real250,
          "7507985874343004353608395630975658497259560530563934171603581492276571727169152244103912954028427680220483.9688103336177372835720739698508227",
          "0.0");
        (case Int.minInt of
           SOME mn =>
             let
               val tMin = SB.chebyshevT 64 (mn, RB.one)
               val uMin = SB.chebyshevU 64 (mn, RB.one)
             in
               Expect.that ("chebyshevT Int.minInt at 1", RB.contains (tMin, RB.one));
               Expect.that ("chebyshevU Int.minInt at 1",
                 RB.containsInt (uMin, IntInf.+ (IntInf.fromInt mn, IntInf.fromInt 1)))
             end
         | NONE => ())
      end
    end

  fun testEllipticThetaWeierstrass () =
    let
      val m = cbFromParts (RB.fromRational P (qFrac (3, 10)), RB.fromRational P (qFrac (1, 10)))
      val n = cbFromParts (RB.fromRational P (qFrac (2, 5)), RB.fromRational P (qFrac (1, 10)))
      val mPi = cbFromParts (RB.fromRational P (qFrac (3, 10)), RB.fromRational P (qFrac (~1, 5)))
      val km = SB.ellipticK P m
      val em = SB.ellipticE P m
      val onem = CB.sub P (CB.one, m)
      val kom = SB.ellipticK P onem
      val eom = SB.ellipticE P onem
      val halfPi = CB.fromRealBall (RC.halfPi P)
      val legendreEll = CB.sub P (CB.sub P (CB.add P (CB.mul P (km, eom), CB.mul P (em, kom)),
                                            CB.mul P (km, kom)),
                                  halfPi)
      val pim = SB.ellipticPi P (n, mPi)
      val pi0 = SB.ellipticPi P (CB.zero, m)

      (* Carlson RF, RD, RJ *)
      val ca = cbFromParts (RB.fromRational P (qFrac (3, 2)), RB.fromRational P (qFrac (1, 4)))
      val cb = cbFromParts (RB.fromRational P (qFrac (9, 4)), RB.fromRational P (qFrac (~1, 2)))
      val cc = cbFromParts (RB.fromRational P (qFrac (7, 2)), RB.fromRational P (qFrac (3, 4)))
      val cd = cbFromParts (RB.fromRational P (qFrac (3, 4)), RB.fromRational P (qFrac (1, 2)))
      val rf = SB.carlsonRF P (ca, cb, cc)
      val rfSym = SB.carlsonRF P (cc, ca, cb)
      val rd = SB.carlsonRD P (ca, cb, cc)
      val rj_cc = SB.carlsonRJ P (ca, cb, cc, cc)
      val rj = SB.carlsonRJ P (ca, cb, cc, cd)
      val rfEllK = SB.carlsonRF P (CB.zero, onem, CB.one)

      (* Jacobi theta: fundamental tau = 0.25 + 1.2i and non-fundamental tau = 2.7 + 0.2i *)
      val z = cbFromParts (RB.fromRational P (qFrac (3, 10)), RB.fromRational P (qFrac (1, 5)))
      val tau = cbFromParts (RB.fromRational P (qFrac (1, 4)), RB.fromRational P (qFrac (6, 5)))
      val th = SB.jacobiTheta P (z, tau)
      val th0 = SB.jacobiTheta P (CB.zero, tau)
      val thQuartic = CB.sub P (CB.powInt P (#t3 th0, 4),
                                CB.add P (CB.powInt P (#t2 th0, 4), CB.powInt P (#t4 th0, 4)))

      val znf = cbFromParts (RB.fromRational P (qFrac (2, 5)), RB.fromRational P (qFrac (3, 20)))
      val taunf = cbFromParts (RB.fromRational P (qFrac (27, 10)), RB.fromRational P (qFrac (1, 5)))
      val thnf = SB.jacobiTheta P (znf, taunf)

      (* Weierstrass invariants and functions *)
      val invs = SB.weierstrassInvariants P tau
      val g2 = #g2 invs
      val g3 = #g3 invs
      val delta = #delta invs
      val deltaCheck = CB.sub P (delta,
        CB.sub P (CB.powInt P (g2, 3), cbScaleRat (CB.sqr P g3, R.fromInt 27)))

      val wp = SB.weierstrassP P (z, tau)
      val wpp = SB.weierstrassPPrime P (z, tau)
      val wz = SB.weierstrassZeta P (z, tau)
      val ws = SB.weierstrassSigma P (z, tau)

      (* Weierstrass ODE: (wp')^2 = 4 wp^3 - g2 wp - g3 *)
      val wpOde = CB.sub P (CB.sqr P wpp,
        CB.sub P (CB.sub P (cbScaleRat (CB.powInt P (wp, 3), R.fromInt 4),
                            CB.mul P (g2, wp)),
                  g3))
      (* Periodicity of wp *)
      val wpP1 = CB.sub P (SB.weierstrassP P (CB.add P (z, CB.one), tau), wp)
      val wpPTau = CB.sub P (SB.weierstrassP P (CB.add P (z, tau), tau), wp)

      (* Half-period eta1 = zeta(1/2, tau), eta2 = zeta(tau/2, tau) *)
      val half = CB.fromRealBall (RB.fromRational P (qFrac (1, 2)))
      val eta1 = SB.weierstrassZeta P (half, tau)
      val eta2 = SB.weierstrassZeta P (CB.mul P (half, tau), tau)
      val twoEta1 = cbScaleRat (eta1, R.fromInt 2)
      val twoEta2 = cbScaleRat (eta2, R.fromInt 2)
      val zetaQ1 = CB.sub P (CB.sub P (SB.weierstrassZeta P (CB.add P (z, CB.one), tau), wz), twoEta1)
      val zetaQTau = CB.sub P (CB.sub P (SB.weierstrassZeta P (CB.add P (z, tau), tau), wz), twoEta2)
      (* Legendre relation: eta1 * tau - eta2 = i * pi *)
      val legRel = CB.sub P (CB.sub P (CB.mul P (eta1, tau), eta2),
                             CB.rect (RB.zero, RC.pi P))
      (* Sigma quasi-periodicity: sigma(z + 1) = -exp(2 * eta1 * (z + 1/2)) * sigma(z) *)
      val sigQ1 = CB.add P (SB.weierstrassSigma P (CB.add P (z, CB.one), tau),
                            CB.mul P (CE.exp P (CB.mul P (twoEta1, CB.add P (z, half))), ws))
      val sigQTau = CB.add P (SB.weierstrassSigma P (CB.add P (z, tau), tau),
                              CB.mul P (CE.exp P (CB.mul P (twoEta2, CB.add P (z, CB.mul P (half, tau)))), ws))
    in
      assertCbEncloses ("ellipticK", km,
        "1.70930682127000770327360292702170862821612761",
        "0.0580352287417932093422531707638406801724266715");
      assertCbEncloses ("ellipticE", em,
        "1.44650225869764631339817363518698274259459446",
        "-0.0446882515821080972363741216266099988579310177");
      assertCbZero ("elliptic Legendre relation", legendreEll, ~190);
      assertCbEncloses ("ellipticPi", pim,
        "2.20733338868241864411486788413031054441937426",
        "0.0228839092323656015486250386739559236985054992");
      assertCbZero ("ellipticPi(0, m) = K(m)", CB.sub P (pi0, km), ~190);

      assertCbEncloses ("carlsonRF", rf,
        "0.650234395740869345970269157114936130982747749",
        "-0.0182387849419327250657702606951084941329149746");
      assertCbZero ("carlsonRF symmetry", CB.sub P (rf, rfSym), ~190);
      assertCbEncloses ("carlsonRD", rd,
        "0.210122237689448458620377439138643617959942211",
        "-0.0388373332771523396525207272991643948868102203");
      assertCbZero ("carlsonRD = carlsonRJ(x,y,z,z)", CB.sub P (rd, rj_cc), ~190);
      assertCbEncloses ("carlsonRJ", rj,
        "0.448937650895259381410921325049698398394514004",
        "-0.163855656935216027529378287742670750890861477");
      assertCbZero ("carlsonRF(0,1-m,1) = K(m)", CB.sub P (rfEllK, km), ~190);

      assertCbEncloses ("jacobiTheta t1", #t1 th,
        "0.683423465061521829168162615903318196110022133",
        "0.448650161286914101797778467663004251709129092");
      assertCbEncloses ("jacobiTheta t2", #t2 th,
        "0.624044723311069066171873615691677289600069201",
        "-0.308234771856832322014752747735471704911129829");
      assertCbEncloses ("jacobiTheta t3", #t3 th,
        "1.03093097915389911480702276136337243778264820",
        "-0.0691970521316863415620649304956526491941062684");
      assertCbEncloses ("jacobiTheta t4", #t4 th,
        "0.969074700508284141367502552299492076160989039",
        "0.0691929794141804828219499566914544547283014705");
      assertCbZero ("jacobi quartic identity", thQuartic, ~190);

      assertCbEncloses ("jacobiTheta non-fund t1", #t1 thnf,
        "-0.807376640337715658033647035103731729112758332",
        "2.09486411715169098998528277522715860009470719");
      assertCbEncloses ("jacobiTheta non-fund t2", #t2 thnf,
        "-0.777867066328737419547168402442664236339878907",
        "1.34379530476037296810154958129933951630278190");
      assertCbEncloses ("jacobiTheta non-fund t3", #t3 thnf,
        "1.93231338899476797622659364666246555791322041",
        "-0.950967526717541136240601283555791342250520882");
      assertCbEncloses ("jacobiTheta non-fund t4", #t4 thnf,
        "-0.784178469742700260233693503452053084823555292",
        "0.347210897890161429184500972638663576869681187");

      assertCbEncloses ("weierstrass g2", g2,
        "129.799540743415256185668156501418853734212837",
        "16.5669585171564531851661913194850442730693620");
      assertCbEncloses ("weierstrass g3", g3,
        "286.194375935656370256422306944430187702029881",
        "-76.2996966143525964665623722929348120134256023");
      assertCbEncloses ("weierstrass delta", delta,
        "25665.849249226541998101441622004887831544977945070645403187740704",
        "2011982.7573069117700094706475395321036735422835262860164755498374");
      assertCbZero ("weierstrass delta identity", deltaCheck, ~160);

      assertCbEncloses ("weierstrassP", wp,
        "3.06965483514513044326973092725367062322562594",
        "-6.14951948802550224664079812661736867762132980");
      assertCbEncloses ("weierstrassPPrime", wpp,
        "11.3053630166140950149923554905283768995949848",
        "46.8148697528571446716175743149658686152362971");
      assertCbEncloses ("weierstrassZeta", wz,
        "2.35182685981749472072828088509793082308032657",
        "-1.63953104908202760469088951229989032618369638");
      assertCbEncloses ("weierstrassSigma", ws,
        "0.303515759760635499365747829141916294077515403",
        "0.199942516147278311259941820844686970088283585");

      assertCbZero ("weierstrass ODE", wpOde, ~160);
      assertCbZero ("weierstrassP periodicity +1", wpP1, ~160);
      assertCbZero ("weierstrassP periodicity +tau", wpPTau, ~160);
      assertCbZero ("weierstrassZeta quasi-period +1", zetaQ1, ~160);
      assertCbZero ("weierstrassZeta quasi-period +tau", zetaQTau, ~160);
      assertCbZero ("weierstrass Legendre relation", legRel, ~160);
      assertCbZero ("weierstrassSigma quasi-period +1", sigQ1, ~160);
      assertCbZero ("weierstrassSigma quasi-period +tau", sigQTau, ~160);

      (* Regressions: carlsonRJ e4 term (previously off by ~1e-11), ellipticPi(0.99,0.01), agmKE large negative m *)
      let
        val rjClose = SB.carlsonRJ P
          (CB.one,
           CB.fromRealBall (RB.fromRational P (qFrac (1001, 1000))),
           CB.fromRealBall (RB.fromRational P (qFrac (1002, 1000))),
           CB.fromRealBall (RB.fromRational P (qFrac (1005, 1000))))
        val ellPiClose = SB.ellipticPi P
          (CB.fromRealBall (RB.fromRational P (qFrac (99, 100))),
           CB.fromRealBall (RB.fromRational P (qFrac (1, 100))))
        val ellKM10000 = SB.ellipticK 128 (CB.fromInt ~10000)
        val ellEM10000 = SB.ellipticE 128 (CB.fromInt ~10000)
      in
        assertCbEncloses ("carlsonRJ near-equal e4 regression", rjClose,
          "0.99611488723503731900295766016159653857415019121044987221880995336548464942904473081022436304663784616620837061096106621156124352762512719576",
          "0.0");
        assertCbEncloses ("ellipticPi(0.99, 0.01) regression", ellPiClose,
          "15.779878410959608353908452333731835442333763178112019834441025707555273409932276074945364649017325929058673438072104314163371171797603049133",
          "0.0");
        assertCbRelMatch ("ellipticK(-10000)", 110, ellKM10000,
          "0.059913397672787116807457818273225338923491470190499016642370218139433635657326615170634845784904400064593617790215973615206437971808394390757",
          "0.0");
        assertCbRelMatch ("ellipticE(-10000)", 110, ellEM10000,
          "100.03245699515570386466846301007679673378505519629317187924220323249531815062344999955439245379996905383975458801622600409971455249869381628",
          "0.0")
      end
    end

  fun testLambertW () =
    let
      val w0 = SB.lambertWReal P (0, RB.fromRational P (qFrac (5, 2)))
      val wm1 = SB.lambertWReal P (~1, RB.fromRational P (qFrac (~1, 4)))
      val w0At0 = SB.lambertWReal P (0, RB.zero)
      val w0AtE = SB.lambertWReal P (0, RC.e P)
      val w0Bad = SB.lambertWReal P (0, RB.fromRational P (qFrac (~1, 2)))
      val wm1Bad = SB.lambertWReal P (~1, RB.fromRational P (qFrac (1, 10)))

      val zNeg = cbFromParts (RB.fromRational P (qFrac (~1, 5)), RB.fromRational P (qFrac (1, 20)))
      val wcM1 = SB.lambertWComplex P (~1, zNeg)
      val zOne = cbFromParts (RB.one, RB.one)
      val wc1 = SB.lambertWComplex P (1, zOne)
      val wc0 = SB.lambertWComplex P (0, zOne)

      val eq0 = CB.sub P (CB.mul P (wc0, CE.exp P wc0), zOne)
      val eqM1 = CB.sub P (CB.mul P (wcM1, CE.exp P wcM1), zNeg)
      val eq1 = CB.sub P (CB.mul P (wc1, CE.exp P wc1), zOne)

      (* Branch cut on (-inf, -1/e] *)
      val cutBall = CB.rect (rbInterval (RB.fromInt ~2, RB.fromInt ~1),
                             rbInterval (RB.fromRational P (qFrac (~1, 10)),
                                         RB.fromRational P (qFrac (1, 10))))
      val wcCut = SB.lambertWComplex P (0, cutBall)
      val wcAbove = SB.lambertWComplex P (0, cbFromParts (RB.fromRational P (qFrac (~3, 2)),
                                                          RB.fromRational P (qFrac (1, 100))))
      val wcBelow = SB.lambertWComplex P (0, cbFromParts (RB.fromRational P (qFrac (~3, 2)),
                                                          RB.fromRational P (qFrac (~1, 100))))
    in
      assertRbEncloses ("lambertWReal branch 0 at 2.5", w0,
        "0.958586356728702912169866781332452140975346909");
      assertRbEncloses ("lambertWReal branch -1 at -0.25", wm1,
        "-2.15329236411034964916909915009298137553620649");
      Expect.that ("W_0(0) = 0", RB.containsZero w0At0);
      assertRbZero ("W_0(e) = 1", RB.sub P (w0AtE, RB.one), ~200);
      Expect.that ("W_0(-0.5) indeterminate", not (RB.isFinite w0Bad));
      Expect.that ("W_-1(0.1) indeterminate", not (RB.isFinite wm1Bad));

      assertCbEncloses ("lambertWComplex branch -1", wcM1,
        "-2.51364643806109040698623716163728565180242958",
        "-0.404552905052380834393637747208179017515611143");
      assertCbEncloses ("lambertWComplex branch 1", wc1,
        "-1.34284894070080430117977459672574472096122156",
        "5.24724937429140120565553181659485156531984644");
      assertCbZero ("W_0(z)*exp(W_0(z)) = z", eq0, ~190);
      assertCbZero ("W_-1(z)*exp(W_-1(z)) = z", eqM1, ~190);
      assertCbZero ("W_1(z)*exp(W_1(z)) = z", eq1, ~190);
      Expect.that ("lambertW cut ball encloses upper edge", CB.overlaps (wcCut, wcAbove));
      Expect.that ("lambertW cut ball encloses lower edge", CB.overlaps (wcCut, wcBelow));

      (* Regressions: Lambert W near -1/e with Im(z) < 0 must land on certified branch k = -1 / +1 *)
      let
        val zBrA = cbFromParts (RB.fromRational 128 (qFrac (~367, 1000)), RB.fromRational 128 (qFrac (~1, 1000)))
        val zBrB = cbFromParts (RB.fromRational 128 (qFrac (~2, 5)), RB.fromRational 128 (qFrac (~1, 1000)))
      in
        assertCbRelMatch ("lambertWComplex k=-1 at -0.367-0.001i", 110, SB.lambertWComplex 128 (~1, zBrA),
          "-3.0909772715367332122324241214581959816423360381888638842500962315911969327826735267483781819916979449610591511082252870185007721323142953917",
          "-7.4583725879093154755944592747469719108243744290856524071970820720013576132348040338656326018468452188729039857115516166058137173559152174424");
        assertCbRelMatch ("lambertWComplex k=-1 at -0.4-0.001i", 110, SB.lambertWComplex 128 (~1, zBrB),
          "-3.0019614477391845887242284588354057339824457160239523319020032115941086581556750420081551148896805474740767691071046805529311287803082488443",
          "-7.469334254194578000994072377864182379650871767329414865235300790824741406879099341841694249654320226584568315766922723940176804537423011843");
        assertCbRelMatch ("lambertWComplex k=1 at -0.367-0.001i", 110, SB.lambertWComplex 128 (1, zBrA),
          "-1.0791479667341463049288732829991411874602065205487274076497097216269326116777995182644969775919467359526488270072490149692225997758901615689",
          "0.036968717885714065239774650146427134573679817709666380284406328190073563775784859481623009961233747006136058278643107145179878079249129980486");
        assertCbRelMatch ("lambertWComplex k=1 at -0.4-0.001i", 110, SB.lambertWComplex 128 (1, zBrB),
          "-0.95011184638446195033179221206874382868717499492641897679233846771644658922914053709485357279552055718005025166740287811677379985743191186337",
          "0.40899461864358760256426070306958949959699907256233334302863239441033662436651430849795380633787960686586107443074333296014714778721079730721")
      end
    end

  val tests =
    Test.describe "realinf/special_part3"
      [Test.it "ortho-poly-and-hypergeom" testOrthoAndHypergeom,
       Test.it "elliptic-theta-weierstrass" testEllipticThetaWeierstrass,
       Test.it "lambert-w" testLambertW]
end

structure SpecialPart3TestMain = Main (struct
  val name = "realinf/special_part3"
  val tests = SpecialPart3Test.tests
end)
val () = SpecialPart3TestMain.main ()
