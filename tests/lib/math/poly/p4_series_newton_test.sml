(* libraries: test/unit rational math/algebra math/nt math/realinf math/poly *)
(* Pillar 4 P4.M1 acceptance tests for PuiseuxSeries (H51), LazySeries (H52),
   AlgSeries (H53), and NewtonPoly (H56) including full plane-curve
   Newton-Puiseux branch and place expansions. *)

structure P4SeriesNewtonTest =
struct
  structure R = Rational
  structure RC = RingCtx
  structure AC = AlgClosure
  structure IP = IntPoly
  structure PC = PolyCtx
  structure MP = MPoly
  structure Pui = PuiseuxSeries
  structure LS = LazySeries
  structure AS = AlgSeries
  structure NP = NewtonPoly

  val check = Expect.that
  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun qi (n : int) : R.t = R.fromIntInf (z n)
  fun q (n : int, d : int) : R.t = R.make (z n, z d)

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    Expect.raises (label, fn MathError.Error {kind, ...} => kind = expected | _ => false, f)

  fun ratRootOpt (c : R.t, n : int) : R.t option =
    if n = 1 then SOME c
    else if c = R.one then SOME R.one
    else if c = R.zero then SOME R.zero
    else NONE

  fun testPuiseuxSeries () =
    let
      val qF = RC.ratFieldCtx
      val qR = #ring qF

      (* Normalization of exponent denominator: x^(2/2) + x^(4/2) + O(x^(6/2)) -> ramification 1 *)
      val sNorm = Pui.fromTerms qR {terms = [(qi 1, q (2, 2)), (qi 1, q (4, 2))], prec = q (6, 2)}
      val () = check ("Puiseux normalization reduces ramification to 1", Pui.ramification sNorm = 1)
      val () = check ("Puiseux valuation = 1", Pui.valuation sNorm = qi 1)

      (* Fractional arithmetic, inversion, nthRoot *)
      val s1 = Pui.fromTerms qR {terms = [(qi 1, q (1, 2)), (qi 1, qi 1)], prec = q (7, 2)}
      val () = check ("Puiseux ramification = 2", Pui.ramification s1 = 2)
      val invS1 = Pui.inv qF s1
      val prodOne = Pui.mul qR (s1, invS1)
      val () = check ("Puiseux s * inv(s) = 1",
        Pui.equal qR (prodOne, Pui.const qR (qi 1, q (3, 1))))

      (* Cube root of x + x^2 + O(x^5) -> x^(1/3) * (1 + x)^(1/3) *)
      val baseS = Pui.fromTerms qR {terms = [(qi 1, qi 1), (qi 1, qi 2)], prec = qi 5}
      val rt3 = Pui.nthRoot qF ratRootOpt (baseS, 3)
      val () = check ("Puiseux nthRoot ramification = 3", Pui.ramification rt3 = 3)
      val () = check ("Puiseux nthRoot valuation = 1/3", Pui.valuation rt3 = q (1, 3))
      val () = check ("Puiseux (s^(1/3))^3 = s",
        Pui.equal qR (Pui.powInt qF (rt3, 3), baseS))

      (* Reversion of s(x) = x^(3/2) + x^2 + O(x^(9/2)) *)
      val sRevIn = Pui.fromTerms qR {terms = [(qi 1, q (3, 2)), (qi 1, qi 2)], prec = q (9, 2)}
      val sRev = Pui.reversion qF ratRootOpt sRevIn
      val () = check ("Puiseux reversion valuation = 2/3", Pui.valuation sRev = q (2, 3))
      val () = check ("Puiseux reversion coeff of x^1 = -2/3",
        Pui.coeff qR (sRev, qi 1) = q (~2, 3))
      val compCheck = Pui.compose qF (sRevIn, sRev)
      val idSeries = Pui.fromTerms qR {terms = [(qi 1, qi 1)], prec = qi 3}
      val () = check ("Puiseux s(s^(-1)(x)) = x", Pui.equal qR (compCheck, idSeries))

      (* Deriv & intFormal round-trip *)
      val dS1 = Pui.deriv qF s1
      val intDS1 = Pui.intFormal qF dS1
      val () = check ("Puiseux intFormal(deriv(s)) = s", Pui.equal qR (intDS1, s1))

      (* Newton-Puiseux roots & factoring of y^2 - x = 0 over AlgClosure *)
      val ac0 = AC.init (MathBudget.default, qF)
      val zeroA = AC.zero ac0
      val oneA = AC.one ac0
      val negOneA = AC.neg (ac0, oneA)
      val acR : R.t AC.elt RC.ring_ctx = {
        name = "Qbar", isCommutative = true, characteristic = z 0,
        zero = zeroA, one = oneA,
        isZero = fn a => #2 (AC.isZero (ac0, a)),
        equal = fn (a, b) => #2 (AC.equal (ac0, a, b)),
        compare = fn (a, b) => String.compare (AC.toString (ac0, a), AC.toString (ac0, b)),
        toString = fn a => AC.toString (ac0, a),
        add = fn (a, b) => AC.add (ac0, a, b),
        sub = fn (a, b) => AC.sub (ac0, a, b),
        neg = fn a => AC.neg (ac0, a),
        mul = fn (a, b) => AC.mul (ac0, a, b),
        fromInt = fn k => AC.fromBase (ac0, R.fromIntInf k),
        invOpt = fn _ => NONE
      }
      val negX = Pui.fromTerms acR {terms = [(negOneA, qi 1)], prec = qi 12}
      val pZero = Pui.zero (qi 12)
      val pOne = Pui.const acR (oneA, qi 12)
      val (ac1, (_, linFacs)) = Pui.factor (ac0, Vector.fromList [negX, pZero, pOne], 4)
      val () = check ("PuiseuxSeries.factor y^2 - x gives 2 linear factors", List.length linFacs = 2)
      val _ = ac1
    in
      ()
    end

  fun testLazySeries () =
    let
      val qF = RC.ratFieldCtx
      val qR = #ring qF

      (* 1. Catalan numbers via pure immutable uFix: C(x) = 1 + x * C(x)^2 *)
      val cat = LS.uFix qR (fn s =>
        LS.uAdd qR (LS.uOne qR, LS.uMul qR (LS.uVar qR, LS.uMul qR (s, s))))
      val catPrefix = List.tabulate (8, fn k => LS.uCoeff (cat, k))
      val expectedCat = List.map qi [1, 1, 2, 5, 14, 42, 132, 429]
      val () = check ("LazySeries Catalan uFix C_0..C_7", catPrefix = expectedCat)

      (* 2. Lambert W tree function via uFix + uExp: T(x) = x * exp(T(x)) *)
      val treeFn = LS.uFix qR (fn s => LS.uMul qR (LS.uVar qR, LS.uExp qF s))
      val () = check ("LazySeries tree function T_1..T_5 = n^(n-1)/n!",
        LS.uCoeff (treeFn, 1) = qi 1
        andalso LS.uCoeff (treeFn, 2) = qi 1
        andalso LS.uCoeff (treeFn, 3) = q (3, 2)
        andalso LS.uCoeff (treeFn, 4) = q (8, 3)
        andalso LS.uCoeff (treeFn, 5) = q (125, 24))

      (* 3. Exponential via integral uFix: E(x) = 1 + integral(E(x)) *)
      val expFix = LS.uFix qR (fn s => LS.uAdd qR (LS.uOne qR, LS.uIntegral qF s))
      val () = check ("LazySeries exp via uIntegral uFix matches uExp(x)",
        LS.uTruncate qR (expFix, 7) = LS.uTruncate qR (LS.uExp qF (LS.uVar qR), 7))

      (* 4. Non-causal uFix cleanly raises Domain *)
      val badFix = LS.uFix qR (fn s => LS.uAdd qR (LS.uOne qR, s))
      val () = expectMathError ("Non-causal uFix raises Domain", MathError.Domain,
        fn () => LS.uCoeff (badFix, 0))

      (* 5. Univariate reversion: sin(x) ~ x - x^3/6 + x^5/120 -> arcsin(x) = x + x^3/6 + 3x^5/40 *)
      val sinLike = LS.uFromPoly qR (Vector.fromList [qi 0, qi 1, qi 0, q (~1, 6), qi 0, q (1, 120)])
      val revSin = LS.uReversion qF sinLike
      val () = check ("LazySeries uReversion sin -> arcsin",
        LS.uCoeff (revSin, 1) = qi 1
        andalso LS.uCoeff (revSin, 3) = q (1, 6)
        andalso LS.uCoeff (revSin, 5) = q (3, 40))

      (* 6. Multivariate lazy series: bivariate Narayana/Catalan fixed point F = 1 + x*F + y*F^2 *)
      val sp2 : MP.ring_spec = {vars = Vector.fromList ["x", "y"]}
      val xM = LS.mVar qR (sp2, 0)
      val yM = LS.mVar qR (sp2, 1)
      val bivF = LS.mFix qR (sp2, fn f =>
        LS.mAdd qR (LS.mOne qR sp2,
          LS.mAdd qR (LS.mMul qR (xM, f), LS.mMul qR (yM, LS.mMul qR (f, f)))))
      (* At x = 0, F(0, y) = Catalan(y): coeff of y^3 is 5; coeff of x*y is 3 (1 + x + y + x^2 + 3xy + 2y^2 + ...) *)
      val () = check ("LazySeries mFix coeff(y^3) = 5", LS.mCoeff qR (bivF, Vector.fromList [0, 3]) = qi 5)
      val () = check ("LazySeries mFix coeff(x*y) = 3", LS.mCoeff qR (bivF, Vector.fromList [1, 1]) = qi 3)
      val invBiv = LS.mInv qF bivF
      val prodOneM = LS.mMul qR (bivF, invBiv)
      val () = check ("LazySeries mInv exact up to deg 4",
        MP.equal qR (LS.mTruncate (prodOneM, 4), MP.const qR (sp2, qi 1)))

      (* 7. Multivariate reversion: g1 = x + x*y, g2 = y + x^2 *)
      val g1 = LS.mAdd qR (xM, LS.mMul qR (xM, yM))
      val g2 = LS.mAdd qR (yM, LS.mMul qR (xM, xM))
      val invG = LS.mReversion qF (Vector.fromList [g1, g2])
      val comp0 = LS.mCompose qR (g1, invG)
      val comp1 = LS.mCompose qR (g2, invG)
      val () = check ("LazySeries mReversion g(g^(-1)) = id up to deg 5",
        MP.equal qR (LS.mTruncate (comp0, 5), MP.var qR (sp2, 0))
        andalso MP.equal qR (LS.mTruncate (comp1, 5), MP.var qR (sp2, 1)))
    in
      ()
    end

  fun testAlgSeries () =
    let
      val qF = RC.ratFieldCtx
      val qR = #ring qF
      val sp1 : MP.ring_spec = {vars = Vector.fromList ["x"]}
      val spXY : MP.ring_spec = {vars = Vector.fromList ["x", "y"]}
      val xP = MP.var qR (spXY, 0)
      val yP = MP.var qR (spXY, 1)

      (* 1. Catalan algebraic series: x*y^2 - y + 1 = 0 with y(0) = 1 *)
      val fCat = MP.add qR (MP.sub qR (MP.mul qR (xP, MP.pow qR (yP, 2)), yP), MP.const qR (spXY, qi 1))
      val sCat = AS.fromImplicitRegular qF {spec = sp1, poly = fCat, constTerm = qi 1}
      val trCat = AS.expand qF (sCat, 6)
      val expectedCat = MP.fromTerms qR (sp1, [
        (qi 1, Vector.fromList [0]), (qi 1, Vector.fromList [1]),
        (qi 2, Vector.fromList [2]), (qi 5, Vector.fromList [3]),
        (qi 14, Vector.fromList [4]), (qi 42, Vector.fromList [5]),
        (qi 132, Vector.fromList [6])
      ])
      val () = check ("AlgSeries Catalan Hensel expansion deg 6", MP.equal qR (trCat, expectedCat))

      (* 2. Exact algebraic identity via resultant add/mul + exact equal:
            (sqrt(1 + x) + sqrt(1 - x))^2 = 2 + 2*sqrt(1 - x^2) *)
      val onePlusX = AS.fromPoly qF (MP.add qR (MP.const qR (sp1, qi 1), MP.var qR (sp1, 0)))
      val oneMinusX = AS.fromPoly qF (MP.sub qR (MP.const qR (sp1, qi 1), MP.var qR (sp1, 0)))
      val oneMinusX2 = AS.fromPoly qF (MP.sub qR (MP.const qR (sp1, qi 1), MP.pow qR (MP.var qR (sp1, 0), 2)))
      val sqP = AS.nthRoot qF (onePlusX, 2, qi 1)
      val sqM = AS.nthRoot qF (oneMinusX, 2, qi 1)
      val sqProd = AS.nthRoot qF (oneMinusX2, 2, qi 1)
      val sumSq = AS.add qF (sqP, sqM)
      val lhs = AS.mul qF (sumSq, sumSq)
      val twoS = AS.const qF (sp1, qi 2)
      val rhs = AS.add qF (twoS, AS.mul qF (twoS, sqProd))
      val () = check ("AlgSeries exact identity (sqrt(1+x)+sqrt(1-x))^2 = 2+2*sqrt(1-x^2)",
        AS.equal qF (lhs, rhs))
      val () = check ("AlgSeries inequality sqrt(1+x) <> sqrt(1-x)",
        not (AS.equal qF (sqP, sqM)))

      (* 3. Singular unramified branch: y^2 - x^2*(1 + x) = 0 with initApprox = x (prec = 2) *)
      val fNode = MP.sub qR (MP.pow qR (yP, 2),
                    MP.mul qR (MP.pow qR (xP, 2), MP.add qR (MP.const qR (spXY, qi 1), xP)))
      val initNode = MP.add qR (MP.var qR (sp1, 0),
                       MP.scale qR (q (1, 2), MP.pow qR (MP.var qR (sp1, 0), 2)))
      val sNode = AS.fromImplicit qF {spec = sp1, poly = fNode, initApprox = initNode, initPrec = 2}
      val () = check ("AlgSeries singular node branch isRegular = false", not (AS.isRegular sNode))
      val trNode = AS.expand qF (sNode, 5)
      (* x * sqrt(1 + x) = x + 1/2 x^2 - 1/8 x^3 + 1/16 x^4 - 5/128 x^5 *)
      val expectedNode = MP.fromTerms qR (sp1, [
        (qi 1, Vector.fromList [1]),
        (q (1, 2), Vector.fromList [2]),
        (q (~1, 8), Vector.fromList [3]),
        (q (1, 16), Vector.fromList [4]),
        (q (~5, 128), Vector.fromList [5])
      ])
      val () = check ("AlgSeries singular branch Hensel lifts to deg 5", MP.equal qR (trNode, expectedNode))

      (* 4. Bivariate algebraic series: sqrt(1 + x + y) *)
      val sp2 : MP.ring_spec = {vars = Vector.fromList ["x", "y"]}
      val bBase = AS.fromPoly qF (MP.add qR (MP.const qR (sp2, qi 1),
                    MP.add qR (MP.var qR (sp2, 0), MP.var qR (sp2, 1))))
      val bRoot = AS.nthRoot qF (bBase, 2, qi 1)
      val bSq = AS.mul qF (bRoot, bRoot)
      val () = check ("AlgSeries bivariate sqrt(1+x+y)^2 = 1+x+y", AS.equal qF (bSq, bBase))
    in
      ()
    end

  fun testNewtonPolyAndPlaneCurvePuiseux () =
    let
      val qF = RC.ratFieldCtx
      val qR = #ring qF

      (* 1. p-adic Newton polygon of 25 + 5*x + x^2 + 5*x^3 + 25*x^4 at p = 5:
            points (0, 2), (1, 1), (2, 0), (3, 1), (4, 2) -> vertices (0,2), (2,0), (4,2), slopes [-1, 1] *)
      val pAdicPoly = IP.fromCoeffs (Vector.fromList (List.map z [25, 5, 1, 5, 25]))
      val np5 = NP.fromIntPolyAtPrime (pAdicPoly, z 5)
      val () = check ("p-adic Newton polygon vertices",
        NP.vertices np5 = [(qi 0, qi 2), (qi 2, qi 0), (qi 4, qi 2)])
      val () = check ("p-adic Newton polygon slopes = [-1, 1]",
        NP.slopes np5 = [qi ~1, qi 1])

      (* 2. Plane-curve Newton-Puiseux helper verifying f(x, y(x)) = O(x^N) *)
      val sp2 : MP.ring_spec = {vars = Vector.fromList ["x", "y"]}
      val xP = MP.var qR (sp2, 0)
      val yP = MP.var qR (sp2, 1)

      fun verifyBranches (ac : R.t AC.closure, curve : R.t MP.mpoly, branches : R.t NP.puiseux_branch list) : bool =
        let
          val acR : R.t AC.elt RC.ring_ctx = {
            name = "Qbar", isCommutative = true, characteristic = z 0,
            zero = AC.zero ac, one = AC.one ac,
            isZero = fn a => #2 (AC.isZero (ac, a)),
            equal = fn (a, b) => #2 (AC.equal (ac, a, b)),
            compare = fn (a, b) => String.compare (AC.toString (ac, a), AC.toString (ac, b)),
            toString = fn a => AC.toString (ac, a),
            add = fn (a, b) => AC.add (ac, a, b),
            sub = fn (a, b) => AC.sub (ac, a, b),
            neg = fn a => AC.neg (ac, a),
            mul = fn (a, b) => AC.mul (ac, a, b),
            fromInt = fn k => AC.fromBase (ac, R.fromIntInf k),
            invOpt = fn _ => NONE
          }
          fun evalCurveAt (s : R.t AC.elt Pui.pser) : bool =
            let
              val ap = Pui.absPrec s
              fun powP (b, e) =
                if e = 0 then Pui.const acR (AC.one ac, ap)
                else
                  let fun go (k, a) = if k <= 1 then a else go (k - 1, Pui.mul acR (a, b))
                  in go (e, b) end
              val total =
                List.foldl (fn ((c, m), acc) =>
                  let
                    val ex = Vector.sub (m, 0)
                    val ey = Vector.sub (m, 1)
                    val xTerm = Pui.fromTerms acR {
                      terms = [(AC.fromBase (ac, c), qi ex)],
                      prec = R.+ (ap, qi ex)
                    }
                    val term = Pui.mul acR (xTerm, powP (s, ey))
                  in
                    Pui.add acR (acc, term)
                  end) (Pui.zero ap) (MP.toTerms curve)
            in
              Pui.isZero total orelse R.>= (Pui.valuation total, R.- (ap, qi 1))
            end
        in
          List.all (fn b => evalCurveAt (#series b)) branches
        end

      val ac0 = AC.init (MathBudget.default, qF)

      (* Curve A: Cusp y^2 - x^3 = 0 *)
      val cusp = MP.sub qR (MP.pow qR (yP, 2), MP.pow qR (xP, 3))
      val npCusp = NP.fromBivariate qR {poly = cusp, xVar = 0, yVar = 1}
      val () = check ("Cusp Newton polygon slope = -3/2", NP.slopes npCusp = [q (~3, 2)])
      val faceCusp = hd (NP.faces npCusp)
      val fpCusp = NP.facePoly qR {poly = cusp, xVar = 0, yVar = 1, face = faceCusp}
      val () = check ("Cusp face polynomial = t - 1", fpCusp = Vector.fromList [qi ~1, qi 1])
      val (ac1, cuspBranches) = NP.puiseuxExpansions (ac0, {
        poly = cusp, xVar = 0, yVar = 1, precTerms = 4, onlyOrigin = true
      })
      val () = check ("Cusp has 2 Puiseux expansions", List.length cuspBranches = 2)
      val () = check ("Cusp expansions have ramification 2 and charExp [3/2]",
        List.all (fn b => #ramification b = 2 andalso #characteristicExps b = [q (3, 2)]) cuspBranches)
      val () = check ("Cusp expansions satisfy f(x, y(x)) = 0", verifyBranches (ac1, cusp, cuspBranches))
      val (ac2, cuspPlaces) = NP.puiseuxPlaces (ac1, {
        poly = cusp, xVar = 0, yVar = 1, precTerms = 4, onlyOrigin = true
      })
      val () = check ("Cusp has 1 geometric place", List.length cuspPlaces = 1)

      (* Curve B: Node y^2 - x^2*(1 + x) = 0 -> 2 distinct smooth places (ramif 1) *)
      val node = MP.sub qR (MP.pow qR (yP, 2),
                   MP.mul qR (MP.pow qR (xP, 2), MP.add qR (MP.const qR (sp2, qi 1), xP)))
      val (ac3, nodePlaces) = NP.puiseuxPlaces (ac2, {
        poly = node, xVar = 0, yVar = 1, precTerms = 5, onlyOrigin = true
      })
      val () = check ("Node has 2 geometric places of ramification 1",
        List.length nodePlaces = 2 andalso List.all (fn b => #ramification b = 1) nodePlaces)
      val () = check ("Node expansions satisfy f(x, y(x)) = 0", verifyBranches (ac3, node, nodePlaces))

      (* Curve C: Two-characteristic-pair singularity (y^2 - x^3)^2 - x^5 * y = 0 *)
      val twoPair = MP.sub qR (MP.pow qR (cusp, 2), MP.mul qR (MP.pow qR (xP, 5), yP))
      val (ac4, tpBranches) = NP.puiseuxExpansions (ac3, {
        poly = twoPair, xVar = 0, yVar = 1, precTerms = 4, onlyOrigin = true
      })
      val () = check ("Two-pair curve has 4 Puiseux expansions", List.length tpBranches = 4)
      val () = check ("Two-pair expansions have ramification 4 and charExps [3/2, 7/4]",
        List.all (fn b => #ramification b = 4 andalso #characteristicExps b = [q (3, 2), q (7, 4)]) tpBranches)
      val () = check ("Two-pair expansions satisfy f(x, y(x)) = 0", verifyBranches (ac4, twoPair, tpBranches))
      val (ac5, tpPlaces) = NP.puiseuxPlaces (ac4, {
        poly = twoPair, xVar = 0, yVar = 1, precTerms = 4, onlyOrigin = true
      })
      val () = check ("Two-pair curve is unibranch (1 geometric place)", List.length tpPlaces = 1)

      (* Curve D: Tacnode (y - x^2)(y - 2x^2) = 0 -> 2 distinct smooth places *)
      val tacnode = MP.mul qR (MP.sub qR (yP, MP.pow qR (xP, 2)),
                               MP.sub qR (yP, MP.scale qR (qi 2, MP.pow qR (xP, 2))))
      val (ac6, tacPlaces) = NP.puiseuxPlaces (ac5, {
        poly = tacnode, xVar = 0, yVar = 1, precTerms = 4, onlyOrigin = true
      })
      val () = check ("Tacnode has 2 distinct smooth places",
        List.length tacPlaces = 2 andalso verifyBranches (ac6, tacnode, tacPlaces))
    in
      ()
    end

  val tests =
    Test.describe "math/poly/p4_series_newton"
      [Test.it "puiseux-series" testPuiseuxSeries,
       Test.it "lazy-series" testLazySeries,
       Test.it "alg-series" testAlgSeries,
       Test.it "newton-poly-and-plane-curve-puiseux" testNewtonPolyAndPlaneCurvePuiseux]
end

structure P4SeriesNewtonTestMain =
  Main (struct val name = "math/poly/p4_series_newton" val tests = P4SeriesNewtonTest.tests end)
val () = P4SeriesNewtonTestMain.main ()
