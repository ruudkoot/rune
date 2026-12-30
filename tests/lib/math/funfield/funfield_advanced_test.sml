(* libraries: test/unit collections random rational math/algebra math/nt math/poly math/linalg sparse/exact math/funfield *)
(* Pillar 5 P5.M5 + P5.M6 black-box acceptance and mathematical self-verifier
   tests: RiemannRoch (Hess Paulus-Hess lattice reduction, Riemann-Roch theorem,
   pole bounds, differentials, Weierstrass gap sequences & Hasse-Schmidt
   Wronskian places, reduction, principal divisors, automorphisms),
   FunClassGroup (Zeta/L-polynomials, functional equation, certified Pic^0,
   discrete logs, S-units & regulators), WittRing (universal S_k/P_k,
   W_n(F_p) = Z/p^n Z, W_n(F_q), W_n(Z)/W_n(Q), Verschiebung, Frobenius,
   Teichmuller, Artin-Schreier-Witt cyclic p^n-extensions), DrinfeldMod (Ore
   rings F{tau}, right division/GCD, Carlitz module, rank-2 j-invariant,
   Hayes rank-1 modules on g = 0 and g = 1 class-number-1 curves, Carlitz
   cyclotomic ray class fields), and FunCft (ray residue rings, ray class
   groups, conductors, Artin reciprocity, conductor-discriminant genus,
   Kummer & Artin-Schreier extensions, norm groups, explicit abelian
   realization, and 16 MiB bomb bounds). *)

structure FunFieldAdvancedTest =
struct
  structure R = Rational
  structure RC = RingCtx
  structure FF = FiniteField
  structure PC = PolyCtx
  structure RF = RatFunc
  structure IP = IntPoly
  structure MP = MPoly
  structure AG = AbelianGroup
  structure FFB = FunFieldBudget
  structure AFF = AlgFunField
  structure FO = FunOrder
  structure PL = Places
  structure DV = Divisor
  structure RR = RiemannRoch
  structure CG = FunClassGroup
  structure WR = WittRing
  structure DM = DrinfeldMod
  structure CFT = FunCft

  val check = Expect.that
  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun qi (n : int) : R.t = R.fromIntInf (z n)

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    Expect.raises (label, fn MathError.Error {kind, ...} => kind = expected | _ => false, f)

  fun polyFromList (fctx : 'a RC.field_ctx) (cs : 'a list) : 'a PC.poly =
    PC.normalize (#ring fctx) (Vector.fromList cs)

  fun qPoly (cs : int list) : R.t PC.poly =
    polyFromList RC.ratFieldCtx (List.map qi cs)

  fun ffPoly (ff : FF.field) (cs : int list) : FF.elt PC.poly =
    polyFromList (FF.fieldCtx ff) (List.map (fn k => FF.ofInt (ff, z k)) cs)

  fun makeP1 (ff : FF.field) : FF.elt AFF.field =
    let
      val ffCtx = FF.finiteFieldCtx ff
      val defP = Vector.fromList [ffPoly ff [0, ~1], ffPoly ff [1]] (* y - x = 0 *)
    in
      AFF.createFiniteFieldPoly (FFB.default, ffCtx, defP, {xName = "x", yName = "y"})
    end

  fun makeEllipticF5 () : FF.field * FF.elt AFF.field =
    let
      val f5 = FF.init (z 5, 1)
      val f5Ff = FF.finiteFieldCtx f5
      val defP = Vector.fromList [ffPoly f5 [4, 4, 0, 4], Vector.fromList [], ffPoly f5 [1]]
    in
      (f5, AFF.createFiniteFieldPoly (FFB.default, f5Ff, defP, {xName = "x", yName = "y"}))
    end

  fun makeHyperellipticF5 () : FF.field * FF.elt AFF.field =
    let
      (* y^2 = x^5 + x + 1 over F_5: smooth genus 2, 1 infinite Weierstrass place *)
      val f5 = FF.init (z 5, 1)
      val f5Ff = FF.finiteFieldCtx f5
      val defP = Vector.fromList [ffPoly f5 [4, 4, 0, 0, 0, 4], Vector.fromList [], ffPoly f5 [1]]
    in
      (f5, AFF.createFiniteFieldPoly (FFB.default, f5Ff, defP, {xName = "x", yName = "y"}))
    end

  fun makeHermitianF4 () : FF.field * FF.elt AFF.field =
    let
      (* y^2 + y = x^3 over F_4: g = 1, h = 9, Pic^0 = Z/3 x Z/3 *)
      val f4 = FF.init (z 2, 2)
      val f4Ff = FF.finiteFieldCtx f4
      val defP = Vector.fromList [ffPoly f4 [0, 0, 0, 1], ffPoly f4 [1], ffPoly f4 [1]]
    in
      (f4, AFF.createFiniteFieldPoly (FFB.default, f4Ff, defP, {xName = "x", yName = "y"}))
    end

  fun makeHermitianF9 () : FF.field * FF.elt AFF.field =
    let
      (* y^3 + y = x^4 over F_9: g = 3, N_1 = 28, L(T) = (1 + 3*T)^6, h = 4096 *)
      val f9 = FF.init (z 3, 2)
      val f9Ff = FF.finiteFieldCtx f9
      val defP = Vector.fromList [ffPoly f9 [0, 0, 0, 0, 2], ffPoly f9 [1], Vector.fromList [], ffPoly f9 [1]]
    in
      (f9, AFF.createFiniteFieldPoly (FFB.default, f9Ff, defP, {xName = "x", yName = "y"}))
    end

  (* Exhaustive mathematical self-verifier for Riemann-Roch space L(D):
     1. Every basis element f satisfies div(f) + D >= 0 (every place valuation!).
     2. dim = Vector.length basis.
     3. Riemann-Roch theorem: l(D) - i(D) = cDeg * (deg(D) + 1 - g).
     4. Linear map K^dim -> L(D) roundtrips with preimage on basis and combinations! *)
  fun verifyRRSpace (label : string, d : 'a DV.divisor) : 'a RR.rr_space =
    let
      val fld = DV.field d
      val bCtx = AFF.baseCtx fld
      val r = #ring bCtx
      val g = AFF.genus fld
      val cDeg = AFF.exactConstantDegree fld
      val rr = RR.riemannRochSpace d
      val dim = #dim rr
      val bVec = #basis rr
      val iD = RR.indexOfSpeciality d
      val rrFormulaOk = (dim - iD = cDeg * (DV.degree d + 1 - g))
      val () = check (label ^ " RR theorem l(D) - i(D) = cDeg*(deg(D)+1-g)", rrFormulaOk)
      val () = check (label ^ " dim = length(basis) = dimension(D)",
        dim = Vector.length bVec andalso dim = RR.dimension d)
      val () = check (label ^ " isSpecial iff i(D) > 0", RR.isSpecial d = (iD > 0))
      val allEffective =
        Vector.all (fn f =>
          not (AFF.isZero (fld, f)) andalso
          DV.isEffective (DV.add (DV.principalDivisor (fld, f), d))) bVec
      val () = check (label ^ " every basis element satisfies div(f) + D >= 0", allEffective)
      (* Verify linear isomorphism map and preimage *)
      val mapRoundtrip =
        if dim = 0 then
          AFF.isZero (fld, MathMap.applyHom (#map rr, Vector.fromList [])) andalso
          Option.isSome (MathMap.preimageHom (#map rr, AFF.zero fld))
        else
          let
            val coords = Vector.tabulate (dim, fn i => #fromInt r (z (i + 1)))
            val elem = MathMap.applyHom (#map rr, coords)
          in
            case MathMap.preimageHom (#map rr, elem) of
              SOME back =>
                Vector.length back = dim andalso
                let
                  fun eqAll i =
                    if i >= dim then true
                    else #equal r (Vector.sub (coords, i), Vector.sub (back, i)) andalso eqAll (i + 1)
                in eqAll 0 end
            | NONE => false
          end
      val () = check (label ^ " map/preimage exact roundtrip", mapRoundtrip)
    in
      rr
    end

  (* ---- Test 1: Riemann-Roch on P^1, Elliptic/F_5, Elliptic/Q, Hyperelliptic/F_5, Hyperelliptic/Q, Hermitian/F_9 ---- *)

  fun testRiemannRochCore () =
    let
      (* 1. P^1 / F_5 *)
      val f5 = FF.init (z 5, 1)
      val p1 = makeP1 f5
      val pInfP1 = hd (PL.infinitePlaces p1)
      val p0P1 = hd (PL.placesAboveLinear (p1, FF.zero f5))
      val p1P1 = hd (PL.placesAboveLinear (p1, FF.one f5))
      val _ = verifyRRSpace ("P^1 L(-P_oo)", DV.neg (DV.fromPlace pInfP1))
      val _ = verifyRRSpace ("P^1 L(0)", DV.zero p1)
      val rr3 = verifyRRSpace ("P^1 L(3*P_oo)", DV.scale (3, DV.fromPlace pInfP1))
      val () = check ("P^1 dim L(3*P_oo) = 4", #dim rr3 = 4)
      val _ = verifyRRSpace ("P^1 L(4*P_oo - 2*P_0)", DV.sub (DV.scale (4, DV.fromPlace pInfP1), DV.scale (2, DV.fromPlace p0P1)))
      val d0P1 = DV.sub (DV.fromPlace p1P1, DV.fromPlace p0P1)
      val () = check ("P^1 every deg-0 divisor is principal",
        case RR.isPrincipalDivisor d0P1 of
          SOME alpha => DV.equal (DV.principalDivisor (p1, alpha), d0P1)
        | NONE => false)
      val () = check ("P^1 gapNumbers = []", List.null (RR.gapNumbers pInfP1))
      val () = check ("P^1 weierstrassPlaces = []", List.null (RR.weierstrassPlaces p1))

      (* 2. Elliptic y^2 = x^3 + x + 1 / F_5 *)
      val (_, eF5) = makeEllipticF5 ()
      val pInfE = hd (PL.infinitePlaces eF5)
      val ratE = PL.rationalPlaces eF5
      val pFin1 = hd (List.filter PL.isFinite ratE)
      val pFin2 = hd (tl (List.filter PL.isFinite ratE))
      val pDeg2 = hd (PL.placesAboveLinear (eF5, FF.ofInt (f5, z 1)))
      val _ = verifyRRSpace ("Ell/F_5 L(-P_oo)", DV.neg (DV.fromPlace pInfE))
      val _ = verifyRRSpace ("Ell/F_5 L(0)", DV.zero eF5)
      val rrE1 = verifyRRSpace ("Ell/F_5 L(P_oo)", DV.fromPlace pInfE)
      val () = check ("Ell/F_5 dim L(P_oo) = 1", #dim rrE1 = 1)
      val rrE2 = verifyRRSpace ("Ell/F_5 L(2*P_oo)", DV.scale (2, DV.fromPlace pInfE))
      val () = check ("Ell/F_5 dim L(2*P_oo) = 2", #dim rrE2 = 2)
      val rrE3 = verifyRRSpace ("Ell/F_5 L(3*P_oo)", DV.scale (3, DV.fromPlace pInfE))
      val () = check ("Ell/F_5 dim L(3*P_oo) = 3", #dim rrE3 = 3)
      val _ = verifyRRSpace ("Ell/F_5 L(P_1 + P_2 - P_oo)",
        DV.sub (DV.add (DV.fromPlace pFin1, DV.fromPlace pFin2), DV.fromPlace pInfE))
      val _ = verifyRRSpace ("Ell/F_5 L(P_deg2 + P_oo)",
        DV.add (DV.fromPlace pDeg2, DV.fromPlace pInfE))
      val holE = RR.holomorphicDifferentials eF5
      val () = check ("Ell/F_5 dim Omega(0) = 1", #dim holE = 1)
      val () = check ("Ell/F_5 holomorphic diff has div = 0",
        DV.isZero (DV.divisorOfDifferential (Vector.sub (#basis holE, 0))))
      val () = check ("Ell/F_5 gapNumbers(P_oo) = [1]", RR.gapNumbers pInfE = [1])
      val () = check ("Ell/F_5 weierstrassWeight(P_oo) = 0", RR.weierstrassWeight pInfE = 0)
      val () = check ("Ell/F_5 P_1 - P_oo is NOT principal",
        not (Option.isSome (RR.isPrincipalDivisor (DV.sub (DV.fromPlace pFin1, DV.fromPlace pInfE)))))
      val divX = DV.principalDivisor (eF5, AFF.baseGen eF5)
      val () = check ("Ell/F_5 isPrincipalDivisor(div(x)) recovers generator",
        case RR.isPrincipalDivisor divX of
          SOME alpha => DV.equal (DV.principalDivisor (eF5, alpha), divX)
        | NONE => false)
      val redRes = RR.reduction (DV.add (DV.scale (2, DV.fromPlace pFin1), DV.fromPlace pFin2), DV.fromPlace pInfE)
      val () = check ("Ell/F_5 reduction produces effective divisor & exact witness",
        DV.isEffective (#reduced redRes) andalso
        DV.equal (DV.add (DV.scale (2, DV.fromPlace pFin1), DV.fromPlace pFin2),
          DV.sub (DV.add (#reduced redRes, DV.scale (#shift redRes, DV.fromPlace pInfE)),
                  DV.principalDivisor (eF5, #witness redRes))))

      (* 3. Elliptic y^2 = x^3 + x + 1 / Q *)
      val eQ = AFF.createRatPoly (FFB.default,
        Vector.fromList [qPoly [~1, ~1, 0, ~1], Vector.fromList [], qPoly [1]], {xName = "x", yName = "y"})
      val pInfQ = hd (PL.infinitePlaces eQ)
      val p0Q = hd (PL.placesAboveLinear (eQ, qi 0))
      val _ = verifyRRSpace ("Ell/Q L(3*P_oo)", DV.scale (3, DV.fromPlace pInfQ))
      val _ = verifyRRSpace ("Ell/Q L(2*P_0 + P_oo)", DV.add (DV.scale (2, DV.fromPlace p0Q), DV.fromPlace pInfQ))
      val () = check ("Ell/Q dim Omega(0) = 1", #dim (RR.holomorphicDifferentials eQ) = 1)
      val () = check ("Ell/Q isLinearlyEquivalent (div0(x), divoo(x))",
        case RR.isLinearlyEquivalent (DV.zeroDivisor (eQ, AFF.baseGen eQ), DV.poleDivisor (eQ, AFF.baseGen eQ)) of
          SOME a => DV.equal (DV.principalDivisor (eQ, a), DV.principalDivisor (eQ, AFF.baseGen eQ))
        | NONE => false)
      val () = expectMathError ("Ell/Q automorphisms raises Unsupported", MathError.Unsupported,
        fn () => RR.automorphisms eQ)
    in
      ()
    end

  (* ---- Test 2: Weierstrass places, gap numbers, and automorphisms (g = 0, 1, 2, 3) ---- *)

  fun testWeierstrassAndAutomorphisms () =
    let
      (* 1. Hyperelliptic y^2 = x^5 + x + 1 / F_5 (g = 2, p = 5 > 2g - 2 = 2 -> classical!) *)
      val (_, hypF5) = makeHyperellipticF5 ()
      val () = check ("Hyp/F_5 genus = 2", AFF.genus hypF5 = 2)
      val pInfH = hd (PL.infinitePlaces hypF5)
      val _ = verifyRRSpace ("Hyp/F_5 L(2*P_oo)", DV.scale (2, DV.fromPlace pInfH))
      val _ = verifyRRSpace ("Hyp/F_5 L(3*P_oo)", DV.scale (3, DV.fromPlace pInfH))
      val _ = verifyRRSpace ("Hyp/F_5 L(K_F)", DV.canonicalDivisor hypF5)
      val () = check ("Hyp/F_5 isSpecial(2*P_oo) = true", RR.isSpecial (DV.scale (2, DV.fromPlace pInfH)))
      val () = check ("Hyp/F_5 gapNumbers(P_oo) = [1, 3]", RR.gapNumbers pInfH = [1, 3])
      val () = check ("Hyp/F_5 weierstrassWeight(P_oo) = 1", RR.weierstrassWeight pInfH = 1)
      val () = check ("Hyp/F_5 isWeierstrassPlace(P_oo)", RR.isWeierstrassPlace pInfH)
      val wHypF5 = RR.weierstrassPlaces hypF5
      val wSumHypF5 = List.foldl (fn ((pl, w), acc) => acc + PL.degree pl * w) 0 wHypF5
      val () = check ("Hyp/F_5 sum deg(P)*w(P) = (g-1)g(g+1) = 6", wSumHypF5 = 6)
      val () = check ("Hyp/F_5 every Weierstrass place has gaps [1, 3] and weight 1",
        List.all (fn (pl, w) => w = 1 andalso RR.gapNumbers pl = [1, 3] andalso RR.weierstrassWeight pl = 1) wHypF5)

      (* 2. Hyperelliptic y^2 = x^5 - x / Q (g = 2, char 0!) *)
      val hypQ = AFF.createRatPoly (FFB.default,
        Vector.fromList [qPoly [0, 1, 0, 0, 0, ~1], Vector.fromList [], qPoly [1]], {xName = "x", yName = "y"})
      val () = check ("Hyp/Q y^2=x^5-x genus = 2", AFF.genus hypQ = 2)
      val wHypQ = RR.weierstrassPlaces hypQ
      val wSumHypQ = List.foldl (fn ((pl, w), acc) => acc + PL.degree pl * w) 0 wHypQ
      val () = check ("Hyp/Q sum deg(P)*w(P) = 6 (4 deg-1 + 1 deg-2)",
        wSumHypQ = 6 andalso List.length wHypQ = 5)
      val () = check ("Hyp/Q every Weierstrass place has gaps [1, 3]",
        List.all (fn (pl, w) => w = 1 andalso RR.gapNumbers pl = [1, 3]) wHypQ)
      val autosHypQ = RR.automorphisms hypQ
      (* Symmetries over Q: (x, +-y), (-x, +-... no sqrt(-1)), (1/x, +-y/x^3)?
         Wait: y^2 = x^5 - x under (1/x, y/x^3): (y/x^3)^2 = (x^5 - x)/x^6 = 1/x - 1/x^5 = -(u^5 - u),
         so over Q: (-1/x, +-y/x^3) gives (y/x^3)^2 = (-1/x)^5 - (-1/x) = -1/x^5 + 1/x = (x^5 - x)/x^6!
         So over Q there are AT LEAST 4 automorphisms: (x, +-y) and (-1/x, +-y/x^3)! *)
      val () = check ("Hyp/Q y^2=x^5-x has >= 4 Q-automorphisms (id, -y, -1/x)", List.length autosHypQ >= 4)

      (* 3. Hermitian curve y^3 + y = x^4 / F_9 (g = 3, wild char 3!) *)
      val (_, hermF9) = makeHermitianF9 ()
      val pInfHerm = hd (PL.infinitePlaces hermF9)
      val () = check ("Hermitian/F_9 gapNumbers(P_oo) = [1, 2, 5] (length 3 = g)",
        RR.gapNumbers pInfHerm = [1, 2, 5])
      val () = check ("Hermitian/F_9 weierstrassWeight(P_oo) = 2",
        RR.weierstrassWeight pInfHerm = 2)
      val _ = verifyRRSpace ("Hermitian/F_9 L(3*P_oo)", DV.scale (3, DV.fromPlace pInfHerm))
      val rrH4 = verifyRRSpace ("Hermitian/F_9 L(4*P_oo)", DV.scale (4, DV.fromPlace pInfHerm))
      val () = check ("Hermitian/F_9 dim L(4*P_oo) = 3 = g (K_F = 4*P_oo)", #dim rrH4 = 3)
      val wHerm = RR.weierstrassPlaces hermF9
      val wSumHerm = List.foldl (fn ((pl, w), acc) => acc + PL.degree pl * w) 0 wHerm
      val () = check ("Hermitian/F_9 weierstrassPlaces finds all 28 F_9-rational places",
        List.length wHerm = 28 andalso wSumHerm = 28)

      (* 4. Automorphisms on P^1(F_2), Elliptic/F_5, Hyperelliptic/F_5 *)
      val f2 = FF.init (z 2, 1)
      val p1F2 = makeP1 f2
      val autosP1F2 = RR.automorphisms p1F2
      val () = check ("Aut(F_2(x)) = PGL_2(F_2) has order 6", List.length autosP1F2 = 6)

      val (_, eF5) = makeEllipticF5 ()
      val autosEF5 = RR.automorphisms eF5
      val () = check ("Aut_{F_5}(y^2=x^3+x+1) has order 18 = 9*2", List.length autosEF5 = 18)
      val xE = AFF.baseGen eF5
      val yE = AFF.gen eF5
      val allPreserveE =
        List.all (fn auto =>
          let
            val sx = MathMap.applyHom (#hom auto, xE)
            val sy = MathMap.applyHom (#hom auto, yE)
            val lhs = AFF.mul (eF5, sy, sy)
            val rhs = AFF.add (eF5, AFF.add (eF5, AFF.pow (eF5, sx, z 3), sx), AFF.one eF5)
          in
            AFF.equal (eF5, lhs, rhs) andalso
            (case MathMap.preimageHom (#hom auto, sy) of
               SOME invY => AFF.equal (eF5, MathMap.applyHom (#hom auto, invY), sy)
             | NONE => false)
          end) autosEF5
      val () = check ("Aut_{F_5}(Ell) every automorphism preserves curve & has exact inverse", allPreserveE)

      val autosHypF5 = RR.automorphisms hypF5
      val () = check ("Aut_{F_5}(y^2=x^5+x+1) has order >= 2 (includes hyperelliptic involution)",
        List.length autosHypF5 >= 2)
    in
      ()
    end

  (* ---- Test 3: FunClassGroup (Zeta, L-polynomials, Pic^0, discrete logs, S-units & regulators) ---- *)

  fun testFunClassGroup () =
    let
      (* 1. P^1 / F_5: trivial class group, S-units with 3 places *)
      val f5 = FF.init (z 5, 1)
      val p1 = makeP1 f5
      val zdP1 = CG.zetaFunction p1
      val () = check ("P^1/F_5 L(T) = 1, h = 1",
        #lPoly zdP1 = IP.one andalso #classNumber zdP1 = z 1)
      val cgP1 = CG.classGroup p1
      val () = check ("P^1/F_5 Pic^0 = 0", #classNumber cgP1 = z 1 andalso AG.order (#group cgP1) = z 1)
      val pInf1 = hd (PL.infinitePlaces p1)
      val p01 = hd (PL.placesAboveLinear (p1, FF.zero f5))
      val p11 = hd (PL.placesAboveLinear (p1, FF.one f5))
      val suP1 = CG.sUnitGroup (p1, [pInf1, p01, p11])
      val () = check ("P^1/F_5 S-units on 3 places: freeRank=2, tors=4, reg=1",
        AG.freeRank (#group suP1) = 2 andalso
        AG.invariants (#group suP1) = [z 4] andalso
        #regulator suP1 = z 1)
      val uTest = MathMap.applyHom (#toElement suP1,
        AG.fromCoords (#group suP1, Vector.fromList [z 2, z ~1, z 3]))
      val () = check ("P^1/F_5 S-unit toElement/preimage exact roundtrip",
        case MathMap.preimageHom (#toElement suP1, uTest) of
          SOME back => back = AG.fromCoords (#group suP1, Vector.fromList [z 2, z ~1, z 3])
        | NONE => false)

      (* 2. Elliptic y^2 = x^3 + x + 1 / F_5: L(T) = 1 + 3T + 5T^2, h = 9, Pic^0 = Z/9Z *)
      val (_, eF5) = makeEllipticF5 ()
      val lE5 = CG.lPolynomial eF5
      val expectedLE5 = IP.fromCoeffs (Vector.fromList [z 1, z 3, z 5])
      val () = check ("Ell/F_5 L_E(T) = 1 + 3T + 5T^2", lE5 = expectedLE5)
      val () = check ("Ell/F_5 classNumber = L(1) = 9", CG.classNumber eF5 = z 9)
      val cgE5 = CG.classGroup eF5
      val () = check ("Ell/F_5 |Pic^0| = 9 and invariants = [9]",
        AG.order (#group cgE5) = z 9 andalso AG.invariants (#group cgE5) = [z 9])
      val pInfE = hd (PL.infinitePlaces eF5)
      val pDeg2E = hd (PL.placesAboveLinear (eF5, FF.ofInt (f5, z 1)))
      val dDeg2 = DV.sub (DV.fromPlace pDeg2E, DV.scale (2, DV.fromPlace pInfE))
      val ordDeg2 = CG.divisorOrder (cgE5, dDeg2)
      val () = check ("Ell/F_5 divisorOrder(P_deg2 - 2*P_oo) divides 9 and isPrincipal exact",
        IntInf.rem (z 9, ordDeg2) = z 0 andalso
        Option.isSome (CG.isPrincipal (cgE5, DV.scale (IntInf.toInt ordDeg2, dDeg2))))
      (* Exhaustive roundtrip on all 9 elements of Pic^0(E/F_5) *)
      val all9Roundtrip =
        List.all (fn k =>
          let
            val elt = AG.fromCoords (#group cgE5, Vector.fromList [z k])
            val divK = MathMap.applyHom (#toDivisor cgE5, elt)
            val back = CG.divisorClass (cgE5, divK)
          in
            back = elt
          end) [0, 1, 2, 3, 4, 5, 6, 7, 8]
      val () = check ("Ell/F_5 toDivisor/fromDivisor exact bijection on all 9 classes", all9Roundtrip)
      (* S-units on {P_oo, P_gen} where P_gen - P_oo has order 9 -> regulator = 9! *)
      val ratE5 = List.filter PL.isFinite (PL.rationalPlaces eF5)
      val pGenE5 =
        case List.find (fn pl => CG.divisorOrder (cgE5, DV.sub (DV.fromPlace pl, DV.fromPlace pInfE)) = z 9) ratE5 of
          SOME pl => pl
        | NONE => hd ratE5
      val suE5 = CG.sUnitGroup (eF5, [pInfE, pGenE5])
      val () = check ("Ell/F_5 S-unit regulator on {P_oo, P_ord9} = 9",
        #regulator suE5 = z 9 andalso CG.regulator (eF5, [pInfE, pGenE5]) = z 9)
      val uFundE5 = Vector.sub (#fundamentalUnits suE5, 0)
      val () = check ("Ell/F_5 fundamental S-unit has |v_oo(u)| = 9",
        Int.abs (PL.valuation (pInfE, uFundE5)) = 9)
      val () = check ("Ell/F_5 S-unit preimage recovers fundamental unit",
        case MathMap.preimageHom (#toElement suE5, uFundE5) of
          SOME e => e = AG.fromCoords (#group suE5, Vector.fromList [z 1, z 0])
        | NONE => false)

      (* 3. Hermitian y^2 + y = x^3 / F_4 (char 2, g = 1): L(T) = (1 + 2T)^2, Pic^0 = Z/3Z x Z/3Z! *)
      val (_, hermF4) = makeHermitianF4 ()
      val lH4 = CG.lPolynomial hermF4
      val () = check ("Hermitian/F_4 L(T) = 1 + 4T + 4T^2 = (1 + 2T)^2",
        lH4 = IP.fromCoeffs (Vector.fromList [z 1, z 4, z 4]))
      val cgH4 = CG.classGroup hermF4
      val () = check ("Hermitian/F_4 Pic^0 = Z/3Z x Z/3Z (invariants [3, 3])",
        AG.invariants (#group cgH4) = [z 3, z 3] andalso #classNumber cgH4 = z 9)
      val pInfH4 = hd (PL.infinitePlaces hermF4)
      val ratH4 = List.filter PL.isFinite (PL.rationalPlaces hermF4)
      val () = check ("Hermitian/F_4 every P - P_oo has order 3",
        List.all (fn pl => CG.divisorOrder (cgH4, DV.sub (DV.fromPlace pl, DV.fromPlace pInfH4)) = z 3) ratH4)

      (* 4. Hyperelliptic y^2 = x^5 + x + 1 / F_5 (g = 2): L-poly functional equation & certified Pic^0! *)
      val (_, hypF5) = makeHyperellipticF5 ()
      val zdHyp = CG.zetaFunction hypF5
      val lHyp = #lPoly zdHyp
      val () = check ("Hyp/F_5 deg(L) = 4 and functional equation a_{4-i} = 5^(2-i)*a_i",
        IP.degree lHyp = 4 andalso
        IP.coeff (lHyp, 0) = z 1 andalso
        IP.coeff (lHyp, 4) = z 25 andalso
        IP.coeff (lHyp, 3) = IntInf.* (z 5, IP.coeff (lHyp, 1)))
      val cgHyp = CG.classGroup hypF5
      val () = check ("Hyp/F_5 |Pic^0| = L(1)", AG.order (#group cgHyp) = #classNumber zdHyp)
      val () = check ("Hyp/F_5 every generator has exact order matching invariant",
        let
          val invs = Vector.fromList (AG.invariants (#group cgHyp))
          val gens = #generators cgHyp
          fun chk i =
            if i >= Vector.length invs then true
            else CG.divisorOrder (cgHyp, Vector.sub (gens, i)) = Vector.sub (invs, i) andalso chk (i + 1)
        in chk 0 end)

      (* 5. Hermitian y^3 + y = x^4 / F_9 (g = 3, char 3): exact L(T) = (1 + 3T)^6, h = 4096! *)
      val (_, hermF9) = makeHermitianF9 ()
      val lH9 = CG.lPolynomial hermF9
      val onePlus3T = IP.fromCoeffs (Vector.fromList [z 1, z 3])
      val expectedLH9 = IP.pow (onePlus3T, 6)
      val () = check ("Hermitian/F_9 L(T) = (1 + 3T)^6", lH9 = expectedLH9)
      val () = check ("Hermitian/F_9 classNumber = 4^6 = 4096", CG.classNumber hermF9 = z 4096)
      val () = check ("Hermitian/F_9 B_1 = 28, B_2 = 0, B_3 = 288",
        CG.numberOfPlacesOfDegree (hermF9, 1) = z 28 andalso
        CG.numberOfPlacesOfDegree (hermF9, 2) = z 0 andalso
        CG.numberOfPlacesOfDegree (hermF9, 3) = z 288)
    in
      ()
    end

  (* ---- Test 4: WittRing (S_k/P_k, W_3(F_p) = Z/p^3 Z, W_3(F_4), char 0, Artin-Schreier-Witt!) ---- *)

  fun testWittRing () =
    let
      (* 1. Universal integer Witt polynomials S_1, P_1 for p = 2 and p = 3 *)
      val s1_2 = WR.wittSumPoly (z 2, 1)
      val p1_2 = WR.wittProdPoly (z 2, 1)
      val s1_3 = WR.wittSumPoly (z 3, 1)
      val p1_3 = WR.wittProdPoly (z 3, 1)
      val zR = RC.intRingCtx
      val () = check ("Witt S_1(p=2) eval at (1, 0; 1, 0) = -1",
        MP.eval zR (s1_2, Vector.fromList [z 1, z 0, z 1, z 0]) = z ~1)
      val () = check ("Witt P_1(p=2) eval at (3, 1; 5, 2) = 9*2 + 25*1 + 2*1*2 = 47",
        MP.eval zR (p1_2, Vector.fromList [z 3, z 1, z 5, z 2]) = z 47)
      val () = check ("Witt S_1(p=3) eval at (1, 0; 1, 0) = -2",
        MP.eval zR (s1_3, Vector.fromList [z 1, z 0, z 1, z 0]) = z ~2)
      val () = check ("Witt P_1(p=3) eval at (2, 1; 3, 2) = 8*2 + 27*1 + 3*1*2 = 49",
        MP.eval zR (p1_3, Vector.fromList [z 2, z 1, z 3, z 2]) = z 49)

      (* 2. Exact ring isomorphism W_3(F_p) = Z/p^3 Z for p = 2, 3, 5 *)
      fun verifyWittFp (pInt : int) =
        let
          val p = z pInt
          val p3 = pInt * pInt * pInt
          val fp = FF.init (p, 1)
          val fpR = #ring (FF.fieldCtx fp)
          val w = WR.create (FFB.default, fpR, p, 3)
          val wCtx = WR.ringCtx w
          val p3Zero = #isZero wCtx (#fromInt wCtx (z p3))
          val p2NonZero = not (#isZero wCtx (#fromInt wCtx (z (pInt * pInt))))
          val () = check ("W_3(F_" ^ Int.toString pInt ^ ") char = p^3", p3Zero andalso p2NonZero)
          (* Verify add, mul, neg, V(F(x)) = F(V(x)) = p*x, invOpt on sample residues mod p^3 *)
          val samples = [0, 1, 2, pInt - 1, pInt, pInt + 1, pInt * pInt + 1, p3 - 1]
          val okIso =
            List.all (fn a =>
              let
                val wa = #fromInt wCtx (z a)
                val vfa = WR.verschiebung (w, WR.frobenius (w, wa))
                val fva = WR.frobenius (w, WR.verschiebung (w, wa))
                val pWa = #fromInt wCtx (z (pInt * a))
                val vfOk = WR.equal (w, vfa, pWa) andalso WR.equal (w, fva, pWa)
                val invOk =
                  if a mod pInt = 0 then not (Option.isSome (WR.invOpt (w, wa)))
                  else
                    case WR.invOpt (w, wa) of
                      SOME wi => WR.equal (w, WR.mul (w, wa, wi), WR.one w)
                    | NONE => false
              in
                vfOk andalso invOk andalso
                List.all (fn b =>
                  let
                    val wb = #fromInt wCtx (z b)
                  in
                    WR.equal (w, WR.add (w, wa, wb), #fromInt wCtx (z (a + b))) andalso
                    WR.equal (w, WR.sub (w, wa, wb), #fromInt wCtx (z (a - b))) andalso
                    WR.equal (w, WR.mul (w, wa, wb), #fromInt wCtx (z (a * b)))
                  end) samples
              end) samples
          val () = check ("W_3(F_" ^ Int.toString pInt ^ ") = Z/" ^ Int.toString p3 ^ "Z & V(F(x))=F(V(x))=p*x", okIso)
        in
          ()
        end
      val () = verifyWittFp 2
      val () = verifyWittFp 3
      val () = verifyWittFp 5

      (* 3. W_3(F_4) with non-trivial Frobenius & Teichmuller multiplicativity *)
      val f4 = FF.init (z 2, 2)
      val f4R = #ring (FF.fieldCtx f4)
      val w4 = WR.create (FFB.default, f4R, z 2, 3)
      val a4 = FF.gen f4
      val b4 = FF.add (f4, a4, FF.one f4)
      val ta = WR.teichmuller (w4, a4)
      val tb = WR.teichmuller (w4, b4)
      val tab = WR.teichmuller (w4, FF.mul (f4, a4, b4))
      val () = check ("W_3(F_4) Teichmuller [a]*[b] = [a*b]", WR.equal (w4, WR.mul (w4, ta, tb), tab))
      val v1 = WR.fromVector (w4, Vector.fromList [a4, b4, FF.one f4])
      val v2 = WR.fromVector (w4, Vector.fromList [b4, FF.one f4, a4])
      val () = check ("W_3(F_4) F is a ring hom: F(v1*v2) = F(v1)*F(v2)",
        WR.equal (w4, WR.frobenius (w4, WR.mul (w4, v1, v2)),
          WR.mul (w4, WR.frobenius (w4, v1), WR.frobenius (w4, v2))))
      val () = check ("W_3(F_4) V(F(v1)) = F(V(v1)) = 2*v1",
        let val w4Ctx = WR.ringCtx w4 in
          WR.equal (w4, WR.verschiebung (w4, WR.frobenius (w4, v1)),
            WR.add (w4, v1, v1)) andalso
          WR.equal (w4, WR.frobenius (w4, WR.verschiebung (w4, v1)),
            #mul w4Ctx (#fromInt w4Ctx (z 2), v1))
        end)
      val () = check ("W_3(F_4) v1 * inv(v1) = 1",
        case WR.invOpt (w4, v1) of
          SOME vi => WR.equal (w4, WR.mul (w4, v1, vi), WR.one w4)
        | NONE => false)

      (* 4. Characteristic-0 Witt rings W_3(Z) and W_2(Q): ghost homomorphism & universal Frobenius *)
      val wZ = WR.create (FFB.default, RC.intRingCtx, z 2, 3)
      val wz1 = WR.fromVector (wZ, Vector.fromList [z 3, z ~1, z 2])
      val wz2 = WR.fromVector (wZ, Vector.fromList [z 5, z 2, z ~1])
      val g1 = WR.ghostComponents (wZ, wz1)
      val g2 = WR.ghostComponents (wZ, wz2)
      val gSum = WR.ghostComponents (wZ, WR.add (wZ, wz1, wz2))
      val gProd = WR.ghostComponents (wZ, WR.mul (wZ, wz1, wz2))
      val () = check ("W_3(Z) ghost is ring homomorphism",
        Vector.tabulate (3, fn i => IntInf.+ (Vector.sub (g1, i), Vector.sub (g2, i))) = gSum andalso
        Vector.tabulate (3, fn i => IntInf.* (Vector.sub (g1, i), Vector.sub (g2, i))) = gProd)
      val gFrob = WR.ghostComponents (wZ, WR.frobenius (wZ, wz1))
      val () = check ("W_3(Z) universal Frobenius w_0(F(x))=w_1(x), w_1(F(x))=w_2(x)",
        Vector.sub (gFrob, 0) = Vector.sub (g1, 1) andalso Vector.sub (gFrob, 1) = Vector.sub (g1, 2))
      val wQ = WR.create (FFB.default, #ring RC.ratFieldCtx, z 2, 2)
      val wq1 = WR.fromVector (wQ, Vector.fromList [qi 1, qi 1])
      val () = check ("W_2(Q) invOpt((1, 1)) = SOME (1, -1/3)",
        case WR.invOpt (wQ, wq1) of
          SOME inv1 => WR.equal (wQ, WR.mul (wQ, wq1, inv1), WR.one wQ)
        | NONE => false)

      (* 5. Artin-Schreier-Witt cyclic p^2-extension over F_2(x): degree 4, genus 1! *)
      val f2 = FF.init (z 2, 1)
      val p1F2 = makeP1 f2
      val wF2 = WR.create (FFB.default, #ring (AFF.fieldCtx p1F2), z 2, 2)
      val aAsw = WR.fromVector (wF2, Vector.fromList [AFF.baseGen p1F2, AFF.zero p1F2])
      val aswTower = WR.artinSchreierWittExtension (p1F2, aAsw, "z")
      val extF2 = #extField aswTower
      val () = check ("ASW/F_2(x) cyclic Z/4Z extension: relDegree=4, absDegree=4, genus=1",
        #relDegree aswTower = 4 andalso AFF.degree extF2 = 4 andalso AFF.genus extF2 = 1)
      val () = check ("ASW/F_2(x) relGen has relative minPoly of degree 4",
        PC.degree (AFF.relMinPoly (aswTower, #relGen aswTower)) = 4)
      (* Reducible a_0 = x^2 - x in wp(F_2(x)) rejected *)
      val x2Mx = AFF.sub (p1F2, AFF.pow (p1F2, AFF.baseGen p1F2, z 2), AFF.baseGen p1F2)
      val () = expectMathError ("ASW reducible a_0 raises NotIrreducible", MathError.NotIrreducible,
        fn () => WR.artinSchreierWittExtension (p1F2, WR.fromVector (wF2, Vector.fromList [x2Mx, AFF.zero p1F2]), "z"))

      (* 6. Artin-Schreier-Witt cyclic degree-9 extension over F_3(x)! *)
      val f3 = FF.init (z 3, 1)
      val p1F3 = makeP1 f3
      val wF3 = WR.create (FFB.default, #ring (AFF.fieldCtx p1F3), z 3, 2)
      val aAsw3 = WR.fromVector (wF3, Vector.fromList [AFF.baseGen p1F3, AFF.zero p1F3])
      val aswTower3 = WR.artinSchreierWittExtension (p1F3, aAsw3, "z")
      val () = check ("ASW/F_3(x) cyclic Z/9Z extension: relDegree=9, absDegree=9",
        #relDegree aswTower3 = 9 andalso AFF.degree (#extField aswTower3) = 9)
    in
      ()
    end

  (* ---- Test 5: DrinfeldMod (Ore rings, Carlitz, rank-2 j-invariant, Hayes rank-1, Carlitz ray class fields) ---- *)

  fun testDrinfeldMod () =
    let
      (* 1. Non-commutative Ore ring F_4{tau} (tau * c = c^2 * tau) *)
      val f4 = FF.init (z 2, 2)
      val f4Ctx = FF.fieldCtx f4
      val ore4 = DM.oreCreateField (f4Ctx, z 2, "tau")
      val a4 = FF.gen f4
      val tau4 = DM.oreTau ore4
      val ca = DM.oreConst (ore4, a4)
      val caSq = DM.oreConst (ore4, FF.mul (f4, a4, a4))
      val () = check ("Ore F_4{tau}: tau * a = a^2 * tau <> a * tau",
        DM.oreEqual (ore4, DM.oreMul (ore4, tau4, ca), DM.oreMul (ore4, caSq, tau4)) andalso
        not (DM.oreEqual (ore4, DM.oreMul (ore4, tau4, ca), DM.oreMul (ore4, ca, tau4))))
      val pA = DM.oreFromCoeffs (ore4, Vector.fromList [FF.one f4, a4, FF.one f4, a4])
      val pB = DM.oreFromCoeffs (ore4, Vector.fromList [a4, FF.one f4])
      val (qDiv, rDiv) = DM.oreRightDivRem (f4Ctx, ore4, pA, pB)
      val () = check ("Ore rightDivRem: a = q*b + r and deg(r) < deg(b)",
        DM.oreEqual (ore4, pA, DM.oreAdd (ore4, DM.oreMul (ore4, qDiv, pB), rDiv)) andalso
        DM.oreDegree rDiv < DM.oreDegree pB)
      val pC = DM.oreMul (ore4, DM.oreFromCoeffs (ore4, Vector.fromList [FF.one f4, a4]), pB)
      val pD = DM.oreMul (ore4, DM.oreFromCoeffs (ore4, Vector.fromList [FF.one f4, FF.add (f4, a4, FF.one f4)]), pB)
      val gcrd = DM.oreRightGcd (f4Ctx, ore4, pC, pD)
      val () = check ("Ore rightGcd(u*b, v*b) = monic(b) when u, v coprime",
        DM.oreEqual (ore4, gcrd, pB))
      val () = check ("Ore oreApply(p*q, x) = oreApply(p, oreApply(q, x))",
        FF.add (f4, DM.oreApply (ore4, DM.oreMul (ore4, pA, pB), a4),
                    DM.oreApply (ore4, pA, DM.oreApply (ore4, pB, a4))) = FF.zero f4)

      (* 2. Carlitz module over F_3(T): homomorphism C_{a*b} = C_a * C_b, torsion & primitive torsion degrees! *)
      val f3 = FF.init (z 3, 1)
      val f3Ff = FF.finiteFieldCtx f3
      val f3R = #ring (#field f3Ff)
      val cm3 = DM.carlitz (f3Ff, "T")
      val ore3 = DM.oreRing cm3
      val () = check ("Carlitz rank = 1", DM.rank cm3 = 1)
      val polyA = ffPoly f3 [1, 0, 1] (* T^2 + 1, irred deg 2 *)
      val polyB = ffPoly f3 [2, 1]    (* T - 1, irred deg 1 *)
      val polyAB = PC.mul f3R (polyA, polyB)
      val ca = DM.evalPolyAction (cm3, polyA)
      val cb = DM.evalPolyAction (cm3, polyB)
      val cab = DM.evalPolyAction (cm3, polyAB)
      val () = check ("Carlitz homomorphism C_{a*b} = C_a * C_b",
        DM.oreEqual (ore3, cab, DM.oreMul (ore3, ca, cb)))
      val torA = DM.torsionPoly (FFB.default, cm3, polyA)
      val primA = DM.primitiveTorsionPoly (FFB.default, cm3, polyA)
      val () = check ("Carlitz deg C_{T^2+1}(X) = 3^2 = 9 and deg Psi_{T^2+1}(X) = Phi_3(T^2+1) = 8",
        PC.degree torA = 9 andalso PC.degree primA = 8)
      val primAB = DM.primitiveTorsionPoly (FFB.default, cm3, polyAB)
      val () = check ("Carlitz deg Psi_{(T^2+1)(T-1)}(X) = 8 * 2 = 16",
        PC.degree primAB = 16)
      val tSq = ffPoly f3 [0, 0, 1] (* T^2 *)
      val primT2 = DM.primitiveTorsionPoly (FFB.default, cm3, tSq)
      val () = check ("Carlitz deg Psi_{T^2}(X) = Phi_3(T^2) = 6", PC.degree primT2 = 6)

      (* 3. Carlitz narrow ray class fields F_q(T)(Lambda[a])! *)
      val cf3_t2p1 = DM.carlitzRayClassField (FFB.default, f3Ff, polyA, {xName = "T", yName = "lam"})
      val () = check ("Carlitz ray class field F_3(T)(Lambda[T^2+1]): deg=8, genus=2",
        AFF.degree cf3_t2p1 = 8 andalso AFF.genus cf3_t2p1 = 2)
      val cf3_t2 = DM.carlitzRayClassField (FFB.default, f3Ff, tSq, {xName = "T", yName = "lam"})
      val () = check ("Carlitz ray class field F_3(T)(Lambda[T^2]): deg=6, genus=1",
        AFF.degree cf3_t2 = 6 andalso AFF.genus cf3_t2 = 1)
      val f2 = FF.init (z 2, 1)
      val f2Ff = FF.finiteFieldCtx f2
      val cf2_deg2 = DM.carlitzRayClassField (FFB.default, f2Ff, ffPoly f2 [1, 1, 1], {xName = "T", yName = "lam"})
      val () = check ("Carlitz ray class field F_2(T)(Lambda[T^2+T+1]): deg=3, genus=0",
        AFF.degree cf2_deg2 = 3 andalso AFF.genus cf2_deg2 = 0)
      val cf2_deg3 = DM.carlitzRayClassField (FFB.default, f2Ff, ffPoly f2 [1, 1, 0, 1], {xName = "T", yName = "lam"})
      val () = check ("Carlitz ray class field F_2(T)(Lambda[T^3+T+1]): deg=7, genus=3",
        AFF.degree cf2_deg3 = 7 andalso AFF.genus cf2_deg3 = 3)

      (* 4. Rank-2 Drinfeld module & j-invariant *)
      val f3Ctx = #field f3Ff
      val ktCtx = RF.fieldCtx f3Ctx
      val tRF = RF.make f3Ctx (ffPoly f3 [0, 1], ffPoly f3 [1])
      val gRF = RF.make f3Ctx (ffPoly f3 [1, 1], ffPoly f3 [1])   (* g = T + 1 *)
      val delRF = RF.make f3Ctx (ffPoly f3 [2, 0, 1], ffPoly f3 [1]) (* Delta = T^2 + 2 *)
      val oreK = DM.oreCreateField (ktCtx, z 3, "tau")
      val phiT2 = DM.oreFromCoeffs (oreK, Vector.fromList [tRF, gRF, delRF])
      val dm2 = DM.fromGenAction (f3Ctx, ktCtx, fn c => RF.make f3Ctx (PC.normalize f3R (Vector.fromList [c]), ffPoly f3 [1]), z 3, tRF, phiT2)
      val () = check ("Rank-2 Drinfeld module rank = 2", DM.rank dm2 = 2)
      val tor2 = DM.torsionPoly (FFB.default, dm2, ffPoly f3 [1, 1]) (* T + 1 *)
      val () = check ("Rank-2 torsion deg Phi_{T+1}(X) = 3^(2*1) = 9", PC.degree tor2 = 9)
      val jVal = DM.jInvariant (ktCtx, dm2)
      val expectedJ = RF.divF f3Ctx (RingCtx.pow (#ring ktCtx) (gRF, z 4), delRF)
      val () = check ("Rank-2 jInvariant = g^(q+1) / Delta", #equal (#ring ktCtx) (jVal, expectedJ))

      (* 5. Hayes sign-normalized rank-1 modules: g = 0 AND g = 1 class-number-1 curves! *)
      val p1F3 = makeP1 f3
      val hm0 = DM.hayesRank1 (p1F3, FF.ofInt (f3, z 2))
      val () = check ("Hayes rank-1 on F_3(x) with s=2: rank=1, deg_tau(Phi_x)=1",
        DM.rank hm0 = 1 andalso DM.oreDegree (DM.evalPolyAction (hm0, ffPoly f3 [0, 1])) = 1)
      (* Elliptic class-number-1 curve y^2 + y = x^3 + x + 1 / F_2! *)
      val ellH1F2 = AFF.createFiniteFieldPoly (FFB.default, f2Ff,
        Vector.fromList [ffPoly f2 [1, 1, 0, 1], ffPoly f2 [1], ffPoly f2 [1]], {xName = "x", yName = "y"})
      val () = check ("y^2+y=x^3+x+1/F_2 has g=1, h=1", AFF.genus ellH1F2 = 1 andalso CG.classNumber ellH1F2 = z 1)
      val hmEll2 = DM.hayesRank1 (ellH1F2, FF.one f2)
      val phiXEll2 = DM.evalPolyAction (hmEll2, ffPoly f2 [0, 1])
      val x2Px = AFF.add (ellH1F2, AFF.pow (ellH1F2, AFF.baseGen ellH1F2, z 2), AFF.baseGen ellH1F2)
      val () = check ("Hayes rank-1 on y^2+y=x^3+x+1/F_2: Phi_x = x + (x^2+x)*tau + tau^2",
        DM.rank hmEll2 = 1 andalso DM.oreDegree phiXEll2 = 2 andalso
        AFF.equal (ellH1F2, Vector.sub (DM.oreToCoeffs phiXEll2, 1), x2Px))
      (* Elliptic class-number-1 curve y^2 = x^3 + 2x + 2 / F_3! *)
      val ellH1F3 = AFF.createFiniteFieldPoly (FFB.default, f3Ff,
        Vector.fromList [ffPoly f3 [1, 1, 0, 2], Vector.fromList [], ffPoly f3 [1]], {xName = "x", yName = "y"})
      val () = check ("y^2=x^3+2x+2/F_3 has g=1, h=1", AFF.genus ellH1F3 = 1 andalso CG.classNumber ellH1F3 = z 1)
      val hmEll3 = DM.hayesRank1 (ellH1F3, FF.one f3)
      val phiXEll3 = DM.evalPolyAction (hmEll3, ffPoly f3 [0, 1])
      val y3Py = AFF.add (ellH1F3, AFF.pow (ellH1F3, AFF.gen ellH1F3, z 3), AFF.gen ellH1F3)
      val () = check ("Hayes rank-1 on y^2=x^3+2x+2/F_3: Phi_x = x + (y^3+y)*tau + tau^2",
        DM.rank hmEll3 = 1 andalso DM.oreDegree phiXEll3 = 2 andalso
        AFF.equal (ellH1F3, Vector.sub (DM.oreToCoeffs phiXEll3, 1), y3Py))
      (* h_F > 1 cleanly rejected *)
      val (_, eF5) = makeEllipticF5 ()
      val () = expectMathError ("Hayes rank-1 on h_F = 9 raises Unsupported", MathError.Unsupported,
        fn () => DM.hayesRank1 (eF5, FF.one (FF.init (z 5, 1))))
    in
      ()
    end

  (* ---- Test 6: FunCft (Ray residue rings, ray class groups, conductors, Artin map, Kummer, AS, normGroup, explicitAbelianField) ---- *)

  fun testFunCft () =
    let
      val f3 = FF.init (z 3, 1)
      val p1F3 = makeP1 f3
      val pInf3 = hd (PL.infinitePlaces p1F3)
      val p0_3 = hd (PL.placesAboveLinear (p1F3, FF.zero f3))
      val p1_3 = hd (PL.placesAboveLinear (p1F3, FF.one f3))
      val pQuad3 = hd (PL.placesAbove (p1F3, ffPoly f3 [1, 0, 1])) (* x^2 + 1 *)

      (* 1. Ray residue ring & ray class group on F_3(x) for tame Carlitz modulus m = P_{x^2+1} + P_oo *)
      val mCarl = DV.add (DV.fromPlace pQuad3, DV.fromPlace pInf3)
      val rrrCarl = CFT.rayResidueRing (p1F3, mCarl)
      val () = check ("RayResidueRing(F_3(x), P_{x^2+1}+P_oo) order = 8*2 = 16", AG.order rrrCarl = z 16)
      val rcgCarl = CFT.rayClassGroup (p1F3, mCarl)
      val () = check ("Cl^0_{P_{x^2+1}+P_oo}(F_3(x)) = Z/8Z",
        AG.invariants (#finitePart rcgCarl) = [z 8])
      (* Subgroup generated by P_1 (degree 1, coprime to m): abelian extension of degree 8, genus 2! *)
      val genInfSub = MathMap.applyHom (#fromDivisor rcgCarl, DV.fromPlace p1_3)
      val abCarl = CFT.abelianExtension (rcgCarl, [genInfSub])
      val () = check ("CFT Carlitz ext: deg=8, exactConstDeg=1, genus=2, cond=m",
        #degree abCarl = 8 andalso #exactConstDeg abCarl = 1 andalso
        #genus abCarl = 2 andalso DV.equal (CFT.conductor abCarl, mCarl))

      (* 2. Wild modulus m = 2*P_0 + P_oo on F_3(x): |U_m| = 2*3*2 = 12, |Cl_m^0| = 6, exact roundtrip! *)
      val mWild = DV.add (DV.scale (2, DV.fromPlace p0_3), DV.fromPlace pInf3)
      val rrrWild = CFT.rayResidueRing (p1F3, mWild)
      val () = check ("RayResidueRing(F_3(x), 2*P_0+P_oo) order = 12", AG.order rrrWild = z 12)
      val rcgWild = CFT.rayClassGroup (p1F3, mWild)
      val () = check ("|Cl^0_{2*P_0+P_oo}(F_3(x))| = 6", AG.order (#finitePart rcgWild) = z 6)
      val wildRoundtrip =
        List.all (fn k =>
          let
            val e = AG.fromCoords (#group rcgWild, Vector.fromList [z 0, z k])
            val d = MathMap.applyHom (#toDivisor rcgWild, e)
            val back = MathMap.applyHom (#fromDivisor rcgWild, d)
          in back = e end) [0, 1, 2, 3, 4, 5]
      val () = check ("Cl_{2*P_0+P_oo} toDivisor/fromDivisor exact on all 6 degree-0 classes", wildRoundtrip)

      (* 3. Elliptic curve ray class group: E/F_5 with m = 2*P_oo -> |Cl^0| = 9 * 5 = 45! *)
      val (f5, eF5) = makeEllipticF5 ()
      val pInfE5 = hd (PL.infinitePlaces eF5)
      val rcgE5 = CFT.rayClassGroup (eF5, DV.scale (2, DV.fromPlace pInfE5))
      val () = check ("Cl^0_{2*P_oo}(Ell/F_5) order = 9 * 5 = 45",
        AG.order (#finitePart rcgE5) = z 45)

      (* 4. Non-minimal modulus conductor drop + Artin map outside conductor! *)
      val mBig = DV.add (DV.fromPlace p0_3, DV.scale (3, DV.fromPlace pInf3))
      val rcgBig = CFT.rayClassGroup (p1F3, mBig)
      (* Build abelian extension of degree 3 ramified ONLY at P_oo (conductor = 3*P_oo)
         by taking the subgroup generated by: degree-1 class at P_1 AND all order-2 elements (tame part)
         AND elements of order 3 at the 2*P_oo level?
         Wait: |Cl^0_{P_0 + 3*P_oo}| = (2 * 2 * 9) / 2 = 18 = Z/2 (+) Z/3 (+) Z/3.
         Let's test wild Artin-Schreier modulus 3*P_oo directly first, and non-minimal m = P_0 + 3*P_oo
         by quotienting by all tame (order-2) elements + degree-1 generator + 1-unit 1+t! *)
      val mAS = DV.scale (3, DV.fromPlace pInf3)
      val rcgAS = CFT.rayClassGroup (p1F3, mAS)
      val () = check ("Cl^0_{3*P_oo}(F_3(x)) = Z/3 x Z/3 (order 9)",
        AG.invariants (#finitePart rcgAS) = [z 3, z 3])
      (* In Cl_{3*P_oo}, subgroup generated by P_0 (deg 1) and div(1 + 1/x) (which kills 1+t -> conductor 3*P_oo!) *)
      val gDeg1AS = MathMap.applyHom (#fromDivisor rcgAS, DV.fromPlace p0_3)
      val onePlusU = AFF.add (p1F3, AFF.one p1F3, AFF.inv (p1F3, AFF.baseGen p1F3))
      (* Wait: 1 + 1/x = (x + 1)/x has pole at x = 0 and zero at x = -1, coprime to P_oo! *)
      val gKillFirstWild = MathMap.applyHom (#fromDivisor rcgAS, DV.principalDivisor (p1F3, onePlusU))
      val abAS = CFT.abelianExtension (rcgAS, [gDeg1AS, gKillFirstWild])
      val () = check ("Artin-Schreier CFT ext: deg=3, exactConstDeg=1, cond=3*P_oo, genus=1",
        #degree abAS = 3 andalso #exactConstDeg abAS = 1 andalso
        DV.equal (CFT.conductor abAS, mAS) andalso #genus abAS = 1)
      (* Explicit realization of Artin-Schreier class field via Schmid reciprocity! *)
      val expAS = CFT.explicitAbelianField (abAS, "w")
      val () = check ("explicitAbelianField (Artin-Schreier deg 3): relDeg=3, genus=1",
        #relDegree expAS = 3 andalso AFF.genus (#extField expAS) = 1)

      (* Non-minimal modulus: mBig = P_0 + 3*P_oo, kill tame part at P_0 via 2*div(u) / index-3 quotient *)
      val gBigDeg1 = MathMap.applyHom (#fromDivisor rcgBig, DV.fromPlace p1_3)
      val gBigKill2 = AG.scale (#group rcgBig, z 3, AG.fromCoords (#group rcgBig, Vector.fromList [z 0, z 0, z 1]))
      val bigInvs = AG.invariants (#finitePart rcgBig)
      val bigAll2Tors = List.tabulate (List.length bigInvs, fn i =>
        AG.fromCoords (#group rcgBig, Vector.tabulate (1 + List.length bigInvs, fn j =>
          if j = 1 + i then z 3 else z 0)))
      val onePlus2U = AFF.add (p1F3, AFF.one p1F3, AFF.inv (p1F3, AFF.add (p1F3, AFF.baseGen p1F3, AFF.one p1F3)))
      val gBigKillW1 = MathMap.applyHom (#fromDivisor rcgBig, DV.principalDivisor (p1F3, onePlus2U))
      val abDrop = CFT.abelianExtension (rcgBig, gBigDeg1 :: gBigKillW1 :: bigAll2Tors)
      val () = check ("Non-minimal modulus P_0+3*P_oo drops conductor strictly to 3*P_oo",
        #degree abDrop = 3 andalso DV.equal (CFT.conductor abDrop, mAS))
      (* Artin map MUST work at P_0 even though P_0 was in modulus (because P_0 is NOT in conductor)! *)
      val _ = CFT.artinMap (abDrop, DV.fromPlace p0_3)
      val () = expectMathError ("Artin map raises Domain on place in conductor", MathError.Domain,
        fn () => CFT.artinMap (abDrop, DV.fromPlace pInf3))
      val _ = gBigKill2

      (* 5. Explicit Kummer & Artin-Schreier extensions + normGroup! *)
      val p1F5 = makeP1 f5
      val x5 = AFF.baseGen p1F5
      val kumE = CFT.kummerExtension (p1F5, 2, AFF.add (p1F5, AFF.add (p1F5, AFF.pow (p1F5, x5, z 3), x5), AFF.one p1F5), "z")
      val () = check ("Kummer y^2=x^3+x+1/F_5: relDeg=2, genus=1",
        #relDegree kumE = 2 andalso AFF.genus (#extField kumE) = 1)
      val kum4 = CFT.kummerExtension (p1F5, 4, x5, "z")
      val () = check ("Kummer y^4=x/F_5: relDeg=4, genus=0",
        #relDegree kum4 = 4 andalso AFF.genus (#extField kum4) = 0)
      val () = expectMathError ("Kummer reducible x^2 raises NotIrreducible", MathError.NotIrreducible,
        fn () => CFT.kummerExtension (p1F5, 2, AFF.mul (p1F5, x5, x5), "z"))
      val () = expectMathError ("Kummer missing mu_3 in F_5 raises Unsupported", MathError.Unsupported,
        fn () => CFT.kummerExtension (p1F5, 3, x5, "z"))

      val asExt3 = CFT.artinSchreierExtension (p1F3, AFF.pow (p1F3, AFF.baseGen p1F3, z 2), "z")
      val () = check ("Artin-Schreier y^3-y=x^2/F_3: relDeg=3, genus=1",
        #relDegree asExt3 = 3 andalso AFF.genus (#extField asExt3) = 1)
      val ngAS = CFT.normGroup (asExt3, mAS)
      val () = check ("normGroup(y^3-y=x^2, 3*P_oo) has exact index 3",
        #index (#normSubgroup ngAS) = SOME (z 3))

      (* 6. Explicit Kummer class field + Pure constant class field + Carlitz class field via explicitAbelianField! *)
      val pInf5 = hd (PL.infinitePlaces p1F5)
      val p0_5 = hd (PL.placesAboveLinear (p1F5, FF.zero f5))
      val p1_5 = hd (PL.placesAboveLinear (p1F5, FF.one f5))
      val mKum = DV.add (DV.fromPlace p0_5, DV.fromPlace pInf5)
      val rcgKum = CFT.rayClassGroup (p1F5, mKum)
      val () = check ("Cl^0_{P_0+P_oo}(F_5(x)) = Z/4Z", AG.invariants (#finitePart rcgKum) = [z 4])
      val subKum = [MathMap.applyHom (#fromDivisor rcgKum, DV.fromPlace p1_5),
                    AG.fromCoords (#group rcgKum, Vector.fromList [z 0, z 2])]
      val abKum = CFT.abelianExtension (rcgKum, subKum)
      val () = check ("CFT Kummer deg-2 ext: deg=2, genus=0, cond=P_0+P_oo",
        #degree abKum = 2 andalso #genus abKum = 0 andalso DV.equal (CFT.conductor abKum, mKum))
      val expKum = CFT.explicitAbelianField (abKum, "w")
      val () = check ("explicitAbelianField (Kummer deg 2): relDeg=2, genus=0",
        #relDegree expKum = 2 andalso AFF.genus (#extField expKum) = 0)
      val ngKum = CFT.normGroup (expKum, mKum)
      val () = check ("normGroup of realized Kummer ext has index 2",
        #index (#normSubgroup ngKum) = SOME (z 2))

      (* Pure constant extension of degree 2 over F_3(x) *)
      val rcgConst = CFT.rayClassGroup (p1F3, DV.zero p1F3)
      val abConst = CFT.abelianExtension (rcgConst, [AG.fromCoords (#group rcgConst, Vector.fromList [z 2])])
      val () = check ("CFT pure constant deg-2 ext: deg=2, exactConstDeg=2, cond=0, genus=0",
        #degree abConst = 2 andalso #exactConstDeg abConst = 2 andalso
        DV.isZero (CFT.conductor abConst) andalso #genus abConst = 0)
      val expConst = CFT.explicitAbelianField (abConst, "w")
      val () = check ("explicitAbelianField (pure constant deg 2): relDeg=2, exactConstDeg=2, genus=0",
        #relDegree expConst = 2 andalso AFF.exactConstantDegree (#extField expConst) = 2 andalso
        AFF.genus (#extField expConst) = 0)

      (* Non-Kummer non-p Carlitz realization over F_2(x), conductor = P_{x^2+x+1}, deg = 3 *)
      val f2 = FF.init (z 2, 1)
      val p1F2 = makeP1 f2
      val pInf2 = hd (PL.infinitePlaces p1F2)
      val pQuad2 = hd (PL.placesAbove (p1F2, ffPoly f2 [1, 1, 1]))
      val rcgF2 = CFT.rayClassGroup (p1F2, DV.fromPlace pQuad2)
      val abF2 = CFT.abelianExtension (rcgF2, [MathMap.applyHom (#fromDivisor rcgF2, DV.fromPlace pInf2)])
      val () = check ("CFT Carlitz deg-3 over F_2(x): deg=3, genus=0, cond=P_{x^2+x+1}",
        #degree abF2 = 3 andalso #genus abF2 = 0 andalso DV.equal (CFT.conductor abF2, DV.fromPlace pQuad2))
      val expF2 = CFT.explicitAbelianField (abF2, "lam")
      val () = check ("explicitAbelianField (Carlitz deg 3 over F_2(x)): relDeg=3, genus=0",
        #relDegree expF2 = 3 andalso AFF.genus (#extField expF2) = 0)
    in
      ()
    end

  (* ---- Test 7: 16 MiB Budget / Bomb Bounds ---- *)

  fun testBombBounds () =
    let
      val bStrict = FFB.strict16MiB
      val f5 = FF.init (z 5, 1)
      val f5Ff = FF.finiteFieldCtx f5
      val f5R = #ring (#field f5Ff)
      val () = expectMathError ("WittRing strict16MiB rejects length > 8", MathError.Budget,
        fn () => WR.create (bStrict, f5R, z 5, #maxWittLength bStrict + 1))
      val cm5 = DM.carlitz (f5Ff, "T")
      val () = expectMathError ("DrinfeldMod strict16MiB rejects torsionPoly deg 5^4 = 625 > 256", MathError.Budget,
        fn () => DM.torsionPoly (bStrict, cm5, ffPoly f5 [1, 0, 0, 0, 1]))
      val p1Strict = AFF.createFiniteFieldPoly (bStrict, f5Ff,
        Vector.fromList [ffPoly f5 [0, ~1], ffPoly f5 [1]], {xName = "x", yName = "y"})
      val pInfS = hd (PL.infinitePlaces p1Strict)
      val () = expectMathError ("RiemannRoch strict16MiB rejects dim > 64", MathError.Budget,
        fn () => RR.riemannRochSpace (DV.scale (#maxRiemannRochDim bStrict + 5, DV.fromPlace pInfS)))
      val () = expectMathError ("DrinfeldMod strict16MiB rejects carlitzRayClassField deg 5^3-1=124 > 16", MathError.Budget,
        fn () => DM.carlitzRayClassField (bStrict, f5Ff, ffPoly f5 [2, 1, 0, 1], {xName = "T", yName = "lam"}))
    in
      ()
    end

  val tests =
    Test.describe "math/funfield/advanced"
      [Test.it "riemann-roch-core" testRiemannRochCore,
       Test.it "weierstrass-and-automorphisms" testWeierstrassAndAutomorphisms,
       Test.it "fun-class-group" testFunClassGroup,
       Test.it "witt-ring" testWittRing,
       Test.it "drinfeld-mod" testDrinfeldMod,
       Test.it "fun-cft" testFunCft,
       Test.it "bomb-bounds-16mib" testBombBounds]
end

structure FunFieldAdvancedTestMain =
  Main (struct val name = "math/funfield/advanced" val tests = FunFieldAdvancedTest.tests end)
val () = FunFieldAdvancedTestMain.main ()
