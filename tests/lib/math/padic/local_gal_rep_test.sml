(* libraries: test/unit rational math/algebra math/nt math/poly math/padic math/realinf *)
(* Comprehensive unit & theorem tests for LocalGalRep (Magma V2.30 H58):
   - Unramified characters, tamely/wildly ramified characters, principal series
   - Steinberg / special representations Sp(n) (x) chi (non-zero monodromy N)
   - Elliptic curve multiplicative reduction root numbers (11a1, 14a1, 15a1, 37a1)
   - Quadratic dihedral/supercuspidal induced representations Ind_{E/Q_p}(chi)
     across unramified, tamely ramified, and wildly ramified (p = 2) quadratic fields
   - Regular & character representations of Galois LocalFields + conductor-discriminant formula
   - Tensor products (Clebsch-Gordan Sp(2) (x) Sp(2) = Sp(3) (+) Sp(1)(1)), dual, det,
     and Frobenius semisimplification on non-semisimple Jordan Frobenius matrices
   - Local functional equation: eps(W) * eps(W^v(1)) = det(W)(-1) across EVERY block type!
   - Global product formula prod_v w_v = 1 for quadratic & composite Dirichlet characters! *)

structure LocalGalRepTest =
struct
  structure LGR = LocalGalRep
  structure LF = LocalField
  structure PE = PadicExt
  structure R = Rational
  structure IP = IntPoly
  structure RP = RatPoly
  structure CB = ComplexBall
  structure RB = RealBall

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun polyZ (desc : int list) : IP.t = IP.fromDescCoeffs (List.map z desc)

  val prec : int = 96

  fun ballClose (a : CB.t, b : CB.t) : bool =
    let
      val diff = CB.sub prec (a, b)
      val ab = CB.abs prec diff
      val tol = RB.fromRational prec (R.make (z 1, IntInf.fromInt 1000000000))
    in
      RB.lt (ab, tol) = RB.SurelyTrue
    end

  fun checkLocalFuncEq (lbl : string, w : LGR.rep) : unit =
    let
      val wDualTwist = LGR.cyclotomicTwist (LGR.dual w, 1)
      val eps1 = LGR.epsilonFactor prec w
      val eps2 = LGR.epsilonFactor prec wDualTwist
      val prod = CB.mul prec (eps1, eps2)
      val rhs = LGR.detAtNegOne prec w
      (* Also check rootNumber lies on unit circle |w| = 1 *)
      val rn = LGR.rootNumber prec w
      val rnAbs = CB.abs prec rn
    in
      Expect.that (lbl ^ "-local-func-eq", ballClose (prod, rhs));
      Expect.that (lbl ^ "-root-number-unit-circle",
        ballClose (CB.fromRealBall rnAbs, CB.one))
    end

  (* 1. Unramified, tame, wild characters, principal series, and global prod_v w_v = 1 *)
  fun testCharactersAndGlobalProduct () =
    let
      (* Unramified character at p = 5 with Frob^-1 |-> 2/3 *)
      val chiUnr = LGR.unramifiedCharRat (z 5, R.make (z 2, z 3))
      (* Tame quadratic character at p = 5 with Frob^-1 |-> 1 *)
      val chiTame = LGR.tameChar (z 5, CB.one, 2, 1)
      (* Principal series chiUnr (+) chiTame *)
      val ps = LGR.principalSeries (chiUnr, chiTame)
      val invPs = LGR.inertiaInvariants prec ps
    in
      Expect.eq Int.toString ("unr-artin", 0, fn () => LGR.artinConductor chiUnr);
      Expect.eq Int.toString ("unr-swan", 0, fn () => LGR.swanConductor chiUnr);
      Expect.that ("unr-isUnram", LGR.isUnramified chiUnr);
      Expect.that ("unr-euler-rat",
        case LGR.eulerFactorRatOpt chiUnr of
          SOME p => p = RP.fromCoeffs (Vector.fromList [R.one, R.make (z (~2), z 3)])
        | NONE => false);
      Expect.that ("unr-eps-is-1", ballClose (LGR.epsilonFactor prec chiUnr, CB.one));
      checkLocalFuncEq ("unr", chiUnr);

      Expect.eq Int.toString ("tame-artin", 1, fn () => LGR.artinConductor chiTame);
      Expect.eq Int.toString ("tame-swan", 0, fn () => LGR.swanConductor chiTame);
      Expect.that ("tame-isTamely", LGR.isTamelyRamified chiTame);
      Expect.that ("tame-euler-1",
        case LGR.eulerFactorRatOpt chiTame of SOME p => p = RP.one | NONE => false);
      checkLocalFuncEq ("tame-5-quad", chiTame);

      (* Tame order-4 odd character mod 5: check functional equation det(-1) = -1 *)
      let
        val chi4 = LGR.tameChar (z 5, CB.one, 4, 1)
      in
        Expect.that ("tame-5-ord4-detNeg1", ballClose (LGR.detAtNegOne prec chi4, CB.fromInt (~1)));
        checkLocalFuncEq ("tame-5-ord4", chi4)
      end;

      (* Wild character mod 2^3 = 8 *)
      let
        val g8 = ZnStar.init (z 8)
        val c8 = ZnStar.conreyChar (g8, z 3)
        val w8 = LGR.localChar (z 2, CB.one, g8, c8)
      in
        Expect.eq Int.toString ("wild-mod8-artin", 3, fn () => LGR.artinConductor w8);
        Expect.eq Int.toString ("wild-mod8-swan", 2, fn () => LGR.swanConductor w8);
        Expect.that ("wild-mod8-not-tame", not (LGR.isTamelyRamified w8));
        checkLocalFuncEq ("wild-mod8", w8)
      end;

      (* Principal series invariants *)
      Expect.eq Int.toString ("ps-dim", 2, fn () => LGR.dimension ps);
      Expect.eq Int.toString ("ps-inertiaDim", 1, fn () => #inertiaDim invPs);
      Expect.eq Int.toString ("ps-artin", 1, fn () => LGR.artinConductor ps);
      checkLocalFuncEq ("ps", ps);

      (* Global product formula prod_v w_v(chi_v) = 1 for primitive quadratic Dirichlet characters!
         Test D = -3 (mod 3), -4 (mod 4), 5 (mod 5), 8 (mod 8), -8 (mod 8),
         12 (mod 12 = 4*3), -15 (mod 15 = 3*5), 24 (mod 24 = 8*3), -24 (mod 24), -35 (mod 35 = 5*7)! *)
      let
        val quadDiscs = [~3, ~4, 5, 8, ~8, 12, ~15, 24, ~24, ~35, 40]
        fun checkGlobalQuad (d : int) =
          let
            val nAbs = Int.abs d
            val nInf = z nAbs
            val g = ZnStar.init nInf
            val gens = ZnStar.gens g
            val invs = AbelianGroup.invariants (ZnStar.abelianGroup g)
            val exps = ListPair.map (fn (gi, di) =>
              if ArithFn.kronecker (z d, gi) = 1 then z 0 else IntInf.quot (di, z 2)) (gens, invs)
            val chi = ZnStar.charFromVec (g, exps)
            val isOdd = ZnStar.charIsOdd (g, chi)
            val facN = #factors (FactorInt.factorInt nInf)
            val wInf = LGR.archimedeanRootNumberSign isOdd
            val prodAll = List.foldl (fn ((p, _), acc) =>
              let
                val locRep = LGR.fromDirichletCharAtPrime (p, g, chi)
                val () = checkLocalFuncEq ("dir-D" ^ Int.toString d ^ "-p" ^ IntInf.toString p, locRep)
              in
                CB.mul prec (acc, LGR.rootNumber prec locRep)
              end) wInf facN
          in
            Expect.that ("global-root-prod-D=" ^ Int.toString d, ballClose (prodAll, CB.one))
          end
      in
        List.app checkGlobalQuad quadDiscs
      end;

      (* Global product for NON-self-dual character chi (x) chi^{-1} mod 15: W(chi) * W(chi^{-1}) = 1 *)
      let
        val g15 = ZnStar.init (z 15)
        val c15 = ZnStar.conreyChar (g15, z 2)
        val c15Conj = ZnStar.charConj (g15, c15)
        fun globalW ch =
          let
            val wInf = LGR.archimedeanRootNumberSign (ZnStar.charIsOdd (g15, ch))
            val w3 = LGR.rootNumber prec (LGR.fromDirichletCharAtPrime (z 3, g15, ch))
            val w5 = LGR.rootNumber prec (LGR.fromDirichletCharAtPrime (z 5, g15, ch))
          in
            CB.mul prec (wInf, CB.mul prec (w3, w5))
          end
        val prodW = CB.mul prec (globalW c15, globalW c15Conj)
      in
        Expect.that ("global-W(chi)*W(chi^-1)=1-mod15", ballClose (prodW, CB.one))
      end
    end

  (* 2. Steinberg / special representations Sp(n) (x) chi, elliptic curve root numbers, Clebsch-Gordan *)
  fun testSteinbergAndElliptic () =
    let
      val sp2 = LGR.steinberg (z 5, 2)
      val sp3 = LGR.steinberg (z 5, 3)
      (* Elliptic curve H^1 at multiplicative reduction:
         split: Sp(2) (x) chi_unr(+p) -> P_p(T) = 1 - T, w_p = -1
         non-split: Sp(2) (x) chi_unr(-p) -> P_p(T) = 1 + T, w_p = +1 *)
      fun ellMult (p : int, split : bool) : LGR.rep =
        let
          val s = if split then R.fromInt p else R.fromInt (~p)
        in
          LGR.special (2, LGR.unramifiedCharRat (z p, s))
        end

      val e11_11 = ellMult (11, true)
      val e37_37 = ellMult (37, false)
      val e14_2 = ellMult (2, false)
      val e14_7 = ellMult (7, true)
      val e15_3 = ellMult (3, true)
      val e15_5 = ellMult (5, false)
      val wInfEll = CB.fromInt (~1)
    in
      Expect.eq Int.toString ("sp2-dim", 2, fn () => LGR.dimension sp2);
      Expect.eq Int.toString ("sp2-inertiaDim", 2, fn () => LGR.inertiaDim sp2);
      Expect.eq Int.toString ("sp2-monoKerDim", 1, fn () => LGR.inertiaMonodromyDim sp2);
      Expect.eq Int.toString ("sp2-artin", 1, fn () => LGR.artinConductor sp2);
      Expect.eq Int.toString ("sp2-swan", 0, fn () => LGR.swanConductor sp2);
      Expect.eq Int.toString ("sp3-artin", 2, fn () => LGR.artinConductor sp3);
      checkLocalFuncEq ("sp2", sp2);
      checkLocalFuncEq ("sp3", sp3);

      (* Ramified twist of Sp(2) *)
      let
        val sp2Tame = LGR.special (2, LGR.tameChar (z 5, CB.one, 4, 1))
      in
        Expect.eq Int.toString ("sp2-tame-artin", 2, fn () => LGR.artinConductor sp2Tame);
        Expect.eq Int.toString ("sp2-tame-inertiaDim", 0, fn () => LGR.inertiaDim sp2Tame);
        checkLocalFuncEq ("sp2-tame", sp2Tame)
      end;

      (* Elliptic curve Euler factors and global root numbers:
         11a1 (rank 0): w = w_oo * w_11 = (-1)*(-1) = +1
         37a1 (rank 1): w = w_oo * w_37 = (-1)*(+1) = -1
         14a1 (rank 0): w = w_oo * w_2 * w_7 = (-1)*(+1)*(-1) = +1
         15a1 (rank 0): w = w_oo * w_3 * w_5 = (-1)*(-1)*(+1) = +1 *)
      Expect.that ("11a1-euler",
        LGR.eulerFactorRatOpt e11_11 = SOME (RP.fromCoeffs (Vector.fromList [R.one, R.fromInt (~1)])));
      Expect.that ("37a1-euler",
        LGR.eulerFactorRatOpt e37_37 = SOME (RP.fromCoeffs (Vector.fromList [R.one, R.one])));
      Expect.that ("11a1-w11=-1", ballClose (LGR.rootNumber prec e11_11, CB.fromInt (~1)));
      Expect.that ("37a1-w37=+1", ballClose (LGR.rootNumber prec e37_37, CB.one));
      Expect.that ("11a1-global-w=+1",
        ballClose (CB.mul prec (wInfEll, LGR.rootNumber prec e11_11), CB.one));
      Expect.that ("37a1-global-w=-1",
        ballClose (CB.mul prec (wInfEll, LGR.rootNumber prec e37_37), CB.fromInt (~1)));
      Expect.that ("14a1-global-w=+1",
        ballClose (CB.mul prec (wInfEll, CB.mul prec (LGR.rootNumber prec e14_2, LGR.rootNumber prec e14_7)), CB.one));
      Expect.that ("15a1-global-w=+1",
        ballClose (CB.mul prec (wInfEll, CB.mul prec (LGR.rootNumber prec e15_3, LGR.rootNumber prec e15_5)), CB.one));
      checkLocalFuncEq ("11a1", e11_11);
      checkLocalFuncEq ("37a1", e37_37);

      (* Clebsch-Gordan: Sp(2) (x) Sp(2) = Sp(3) (+) Sp(1)(1) *)
      let
        val lhs = LGR.tensor (sp2, sp2)
        val rhs = LGR.directSum (sp3, LGR.cyclotomicChar (z 5, 1))
      in
        Expect.eq Int.toString ("cg-dim", 4, fn () => LGR.dimension lhs);
        Expect.eq Int.toString ("cg-artin", LGR.artinConductor rhs, fn () => LGR.artinConductor lhs);
        Expect.that ("cg-euler-match", LGR.eulerFactorRatOpt lhs = LGR.eulerFactorRatOpt rhs);
        Expect.that ("cg-eps-match", ballClose (LGR.epsilonFactor prec lhs, LGR.epsilonFactor prec rhs));
        checkLocalFuncEq ("cg-sp2xsp2", lhs)
      end
    end

  (* 3. Dihedral / supercuspidal induced representations Ind_{E/Q_p}(chi) *)
  fun testInducedSupercuspidal () =
    let
      (* (a) Unramified quadratic E = Q_{5^2} with tame supercuspidal character of order 6 (6 | 24, does not factor through norm!) *)
      val q52 = LF.fromTower (PE.unramified (z 5, 2, PE.FreePrec 10))
      val indUnr5 = LGR.inducedQuadUnram (q52, CB.one)
      val indTame5 = LGR.inducedQuadTame {quadField = q52, frobVal = CB.one, orderM = 6, expK = 1}

      (* (b) Tamely ramified quadratic E = Q_5(sqrt 5) with unramified and tame characters *)
      val q5s5 = LF.fromIntPoly (z 5, polyZ [1, 0, ~5], PE.FreePrec 16)
      val indRam5Unr = LGR.inducedQuadUnram (q5s5, CB.one)
      val indRam5Tame = LGR.inducedQuadTame {quadField = q5s5, frobVal = CB.one, orderM = 4, expK = 1}

      (* (c) Wildly ramified quadratic E = Q_2(sqrt 2) (discVal = 3) and E = Q_2(i) (discVal = 2) *)
      val q2s2 = LF.fromIntPoly (z 2, polyZ [1, 0, ~2], PE.FreePrec 18)
      val q2i = LF.fromIntPoly (z 2, polyZ [1, 0, 1], PE.FreePrec 18)
      val indQ2s2 = LGR.inducedQuadUnram (q2s2, CB.one)
      val indQ2i = LGR.inducedQuadUnram (q2i, CB.one)

      (* (d) Wild supercuspidal over Q_2(i): character chi of conductor pi^2 (non-trivial on (1 + pi O_E)/(1 + 2 O_E) ~= C_2!) *)
      val tw2i = LF.tower q2i
      fun wildPhaseQ2i (u : PE.elt) : R.t =
        (* On O_E^x / (1 + pi^2 O_E) ~= C_2 generated by 1 + pi = i (mod 2):
           detect pi^1 coefficient of u - 1 mod 2! *)
        let
          val diff = PE.sub (tw2i, u, PE.one tw2i)
        in
          if PE.isZero diff orelse PE.valuation diff >= 2 then R.zero
          else R.make (z 1, z 2)
        end
      val indWildQ2i = LGR.inducedQuad {
        quadField = q2i,
        frobVal = CB.one,
        condExp = 2,
        unitPhase = wildPhaseQ2i
      }
    in
      (* Unramified quadratic E = Q_{5^2} *)
      Expect.eq Int.toString ("ind-q52-unr-artin", 0, fn () => LGR.artinConductor indUnr5);
      Expect.eq Int.toString ("ind-q52-unr-inertia", 2, fn () => LGR.inertiaDim indUnr5);
      Expect.that ("ind-q52-unr-euler",
        LGR.eulerFactorRatOpt indUnr5 = SOME (RP.fromCoeffs (Vector.fromList [R.one, R.zero, R.fromInt (~1)])));
      checkLocalFuncEq ("ind-q52-unr", indUnr5);

      Expect.eq Int.toString ("ind-q52-tame-artin", 2, fn () => LGR.artinConductor indTame5);
      Expect.eq Int.toString ("ind-q52-tame-swan", 0, fn () => LGR.swanConductor indTame5);
      Expect.eq Int.toString ("ind-q52-tame-inertia", 0, fn () => LGR.inertiaDim indTame5);
      checkLocalFuncEq ("ind-q52-tame-supercuspidal", indTame5);

      (* Ramified quadratic E = Q_5(sqrt 5) *)
      Expect.eq Int.toString ("ind-q5s5-unr-artin", 1, fn () => LGR.artinConductor indRam5Unr);
      Expect.eq Int.toString ("ind-q5s5-unr-swan", 0, fn () => LGR.swanConductor indRam5Unr);
      Expect.eq Int.toString ("ind-q5s5-unr-inertia", 1, fn () => LGR.inertiaDim indRam5Unr);
      checkLocalFuncEq ("ind-q5s5-unr", indRam5Unr);

      Expect.eq Int.toString ("ind-q5s5-tame-artin", 2, fn () => LGR.artinConductor indRam5Tame);
      Expect.eq Int.toString ("ind-q5s5-tame-swan", 0, fn () => LGR.swanConductor indRam5Tame);
      checkLocalFuncEq ("ind-q5s5-tame-supercuspidal", indRam5Tame);

      (* Wild quadratic E = Q_2(sqrt 2), Q_2(i) *)
      Expect.eq Int.toString ("ind-q2s2-artin", 3, fn () => LGR.artinConductor indQ2s2);
      Expect.eq Int.toString ("ind-q2s2-swan", 2, fn () => LGR.swanConductor indQ2s2);
      checkLocalFuncEq ("ind-q2s2", indQ2s2);

      Expect.eq Int.toString ("ind-q2i-artin", 2, fn () => LGR.artinConductor indQ2i);
      Expect.eq Int.toString ("ind-q2i-swan", 1, fn () => LGR.swanConductor indQ2i);
      checkLocalFuncEq ("ind-q2i", indQ2i);

      (* Wild supercuspidal over Q_2(i): a = disc(2) + f(1)*cond(2) = 4, sw = 4 - 2 = 2 *)
      Expect.eq Int.toString ("ind-q2i-wild-artin", 4, fn () => LGR.artinConductor indWildQ2i);
      Expect.eq Int.toString ("ind-q2i-wild-swan", 2, fn () => LGR.swanConductor indWildQ2i);
      checkLocalFuncEq ("ind-q2i-wild-supercuspidal", indWildQ2i)
    end

  (* 4. Conductor-discriminant formula on Galois LocalFields & Frobenius semisimplification *)
  fun testConductorDiscriminantAndSemisimplification () =
    let
      (* Conductor-discriminant formula: a(C[Gal(L/Q_p)]) = v_p(Disc(L / Q_p))! *)
      val galoisFields = [
        ("q2-sqrt2", LF.fromIntPoly (z 2, polyZ [1, 0, ~2], PE.FreePrec 20)),
        ("q2-i",     LF.fromIntPoly (z 2, polyZ [1, 0, 1], PE.FreePrec 20)),
        ("q2-zeta8", LF.fromIntPoly (z 2, polyZ [1, 0, 0, 0, 1], PE.FreePrec 24)),
        ("q3-zeta9", LF.fromIntPoly (z 3, polyZ [1, 0, 0, 1, 0, 0, 1], PE.FreePrec 30)),
        ("q5-5^(1/4)", LF.fromIntPoly (z 5, polyZ [1, 0, 0, 0, ~5], PE.FreePrec 20)),
        ("q5-ur3",   LF.fromTower (PE.unramified (z 5, 3, PE.FreePrec 12)))
      ]
      val () = List.app (fn (lbl, lf) =>
        let
          val reg = LGR.fromLocalFieldRegular lf
          val dVal = LF.discVal lf
          val e = LF.ramIndex lf
          val f = LF.inertiaDeg lf
        in
          Expect.eq Int.toString (lbl ^ "-cond-disc", dVal, fn () => LGR.artinConductor reg);
          Expect.eq Int.toString (lbl ^ "-reg-inertiaDim", f, fn () => LGR.inertiaDim reg);
          Expect.eq Int.toString (lbl ^ "-reg-swan", dVal - (e * f - f), fn () => LGR.swanConductor reg)
        end) galoisFields

      (* Check explicit character decomposition of Q_2(zeta_8):
         G = C_2 x C_2 has 4 1D chars: 1 (cond 0), chi_{-4} (cond 2), chi_8 (cond 3), chi_{-8} (cond 3).
         Sum of Artin conductors = 0 + 2 + 3 + 3 = 8 = discVal(Q_2(zeta_8))! *)
      val q2z8 = LF.fromIntPoly (z 2, polyZ [1, 0, 0, 0, 1], PE.FreePrec 24)
      val ag = LF.automorphismGroup q2z8
      val tbl = #mulTable ag
      (* Build the 3 nontrivial 1D characters of C_2 x C_2 by picking each order-2 kernel *)
      val nonId = [1, 2, 3]
      val conds = List.map (fn kerIdx =>
        let
          val traces = Vector.tabulate (4, fn i =>
            if i = 0 orelse i = kerIdx then R.one else R.fromInt (~1))
          val rep1 = LGR.fromLocalFieldChar {
            localField = q2z8, dim = 1, traceVals = traces, frobValsOpt = NONE
          }
        in
          LGR.artinConductor rep1
        end) nonId
      val _ = tbl
      val sumConds = List.foldl op+ 0 conds

      (* Non-semisimple unramified Frobenius Jordan block [[2, 1], [0, 2]] with N = 0 *)
      val frobJordan = Vector.fromList [
        Vector.fromList [CB.fromInt 2, CB.one],
        Vector.fromList [CB.zero, CB.fromInt 2]
      ]
      val zeroMat2 = Vector.fromList [
        Vector.fromList [CB.zero, CB.zero],
        Vector.fromList [CB.zero, CB.zero]
      ]
      val nonSS = LGR.fromUnramMatrices (z 5, frobJordan, zeroMat2)
      val ss = LGR.frobeniusSemisimplify nonSS
      val eul1 = LGR.eulerFactor prec nonSS
      val eul2 = LGR.eulerFactor prec ss
    in
      Expect.eq Int.toString ("q2z8-sum-char-conds", 8, fn () => sumConds);
      Expect.that ("jordan-not-semisimple", not (LGR.isSemisimple nonSS));
      Expect.that ("semisimplified-is-semisimple", LGR.isSemisimple ss);
      Expect.eq Int.toString ("semisimplified-dim", 2, fn () => LGR.dimension ss);
      Expect.that ("semisimplify-preserves-euler",
        Vector.length eul1 = Vector.length eul2 andalso
        List.all (fn i => ballClose (Vector.sub (eul1, i), Vector.sub (eul2, i)))
          (List.tabulate (Vector.length eul1, fn i => i)));
      checkLocalFuncEq ("unram-jordan", nonSS);
      checkLocalFuncEq ("unram-jordan-ss", ss)
    end

  val tests =
    Test.describe "math/padic/local_gal_rep"
      [Test.it "characters-and-global-root-product" testCharactersAndGlobalProduct,
       Test.it "steinberg-elliptic-and-clebsch-gordan" testSteinbergAndElliptic,
       Test.it "induced-quadratic-supercuspidal" testInducedSupercuspidal,
       Test.it "conductor-discriminant-and-semisimplification" testConductorDiscriminantAndSemisimplification]
end

structure LocalGalRepTestMain =
  Main (struct val name = "math/padic/local_gal_rep" val tests = LocalGalRepTest.tests end)
val () = LocalGalRepTestMain.main ()
