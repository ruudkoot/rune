(* libraries: test/unit rational random collections math/algebra math/nt math/poly math/linalg sparse/exact math/commalg compat/magma/commalg *)
(* End-to-end acceptance tests for all 13 typed Magma V2.30 compatibility
   facades in `lib/compat/magma/commalg`:
   1. MagmaRngPol (`H24`)
   2. MagmaRngMPol (`H25`)
   3. MagmaRngSer (`H51`)
   4. MagmaRngLaz (`H52`)
   5. MagmaRngPowAlg (`H53`)
   6. MagmaNwtnPgon (`H56`)
   7. MagmaGB (`H115`)
   8. MagmaIdeal (`H116`)
   9. MagmaRngMPolLoc (`H117`)
   10. MagmaAlgAff (`H118`)
   11. MagmaPMod (`H119`)
   12. MagmaRngInvar (`H120`)
   13. MagmaRngDiff (`H121`)

   Pure SML '97; zero mutable refs, strictly ASCII, 16 MiB fixed-heap safe. *)
structure CommAlgCompatTest =
struct
  structure R = Rational
  structure RC = RingCtx
  structure FF = FiniteField
  structure IP = IntPoly
  structure RP = RatPoly
  structure PC = PolyCtx
  structure MP = MPoly
  structure GC = GroebnerCtx
  structure RF = RatFunc
  structure PS = PuiseuxSeries
  structure LS = LazySeries
  structure AC = AlgClosure
  structure MB = MathBudget

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun qi (n : int) : R.t = R.fromInt n
  fun qr (a : int, b : int) : R.t = R.make (z a, z b)

  val qF : R.t RC.field_ctx = RC.ratFieldCtx
  val qR : R.t RC.ring_ctx = #ring qF

  val ff5Obj : FF.field = FF.init (z 5, 1)
  val ff5 : FF.elt RC.finite_field_ctx = FF.finiteFieldCtx ff5Obj
  val f5F : FF.elt RC.field_ctx = #field ff5
  val f5R : FF.elt RC.ring_ctx = #ring f5F

  val bdg : MB.t = MB.default

  fun factorUniQ (p : R.t PC.poly) : R.t * (R.t PC.poly * int) list =
    let
      val (lc, facs) = PolyFactor.factorRatPoly (RP.fromCoeffs p)
    in
      (lc, List.map (fn (g, e) => (RP.toCoeffs g, e)) facs)
    end

  fun mkSpec (vs : string list) : MP.ring_spec = {vars = Vector.fromList vs}
  fun mkM (es : int list) : MP.mono = Vector.fromList es

  fun mpQ (sp : MP.ring_spec, terms : (int * int list) list) : R.t MP.mpoly =
    MP.fromTerms qR (sp, List.map (fn (c, es) => (qi c, mkM es)) terms)

  fun mpZ (sp : MP.ring_spec, terms : (int * int list) list) : IntInf.int MP.mpoly =
    MP.fromTerms RC.intRingCtx (sp, List.map (fn (c, es) => (z c, mkM es)) terms)

  fun mpF5 (sp : MP.ring_spec, terms : (int * int list) list) : FF.elt MP.mpoly =
    MP.fromTerms f5R (sp, List.map (fn (c, es) => (FF.ofInt (ff5Obj, z c), mkM es)) terms)

  fun qPoly (cs : int list) : R.t PC.poly =
    PC.normalize qR (Vector.fromList (List.map qi cs))

  fun f5Poly (cs : int list) : FF.elt PC.poly =
    PC.normalize f5R (Vector.fromList (List.map (fn k => FF.ofInt (ff5Obj, z k)) cs))

  fun rfQ (numCs : int list, denCs : int list) : R.t RF.rfrac =
    RF.make qF (qPoly numCs, qPoly denCs)

  fun polyEq (rCtx : 'a RC.ring_ctx) (a : 'a PC.poly, b : 'a PC.poly) : bool =
    PC.degree (PC.sub rCtx (a, b)) = ~1

  fun expectInt (label : string, expected : int, actual : int) : unit =
    Expect.eq Int.toString (label, expected, fn () => actual)

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    Expect.raises
      (label,
       fn MathError.Error {kind, ...} => kind = expected | _ => false,
       f)

  (* ---- 1. MagmaRngPol (H24) ---- *)
  fun testMagmaRngPol () =
    let
      val pQ = MagmaRngPol.PolynomialRing qF
      (* f = 2x^2 - 2 = 2(x - 1)(x + 1), g = x^2 - 2x + 1 = (x - 1)^2 *)
      val f = qPoly [~2, 0, 2]
      val g = qPoly [1, ~2, 1]
      val () = expectInt ("MagmaRngPol.Degree", 2, MagmaRngPol.Degree f)
      val () = expectInt ("MagmaRngPol.Degree zero", ~1, MagmaRngPol.Degree (qPoly []))
      val () = Expect.that ("MagmaRngPol.LeadingCoefficient",
        MagmaRngPol.LeadingCoefficient (pQ, f) = qi 2)
      val () = Expect.that ("MagmaRngPol.LeadingCoefficient zero",
        MagmaRngPol.LeadingCoefficient (pQ, qPoly []) = R.zero)
      val () = Expect.that ("MagmaRngPol.Derivative",
        polyEq qR (MagmaRngPol.Derivative (pQ, f), qPoly [0, 4]))
      val d = MagmaRngPol.Gcd (pQ, f, g)
      val () = Expect.that ("MagmaRngPol.Gcd", polyEq qR (d, qPoly [~1, 1]))
      val (dx, u, v) = MagmaRngPol.Xgcd (pQ, f, g)
      val () = Expect.that ("MagmaRngPol.Xgcd Bezout",
        polyEq qR (dx, d)
        andalso polyEq qR (PC.add qR (PC.mul qR (u, f), PC.mul qR (v, g)), dx))
      val () = Expect.that ("MagmaRngPol.Resultant shared root = 0",
        MagmaRngPol.Resultant (pQ, f, g) = R.zero)
      val () = Expect.that ("MagmaRngPol.Resultant coprime",
        MagmaRngPol.Resultant (pQ, qPoly [~1, 1], qPoly [~2, 1]) = qi ~1)
      val () = Expect.that ("MagmaRngPol.Discriminant x^2 - 1 = 4",
        MagmaRngPol.Discriminant (pQ, qPoly [~1, 0, 1]) = qi 4)

      (* FactorizationQ: Magma multi-return order (factors, leadCoeff) *)
      val (facsQ, lcQ) = MagmaRngPol.FactorizationQ (RP.fromCoeffs f)
      val () = Expect.that ("MagmaRngPol.FactorizationQ lc = 2", lcQ = qi 2)
      val () = expectInt ("MagmaRngPol.FactorizationQ count = 2", 2, List.length facsQ)

      (* FactorizationFF and RootsFF over F_5: x^2 - 1 = (x - 1)(x - 4) *)
      val fF5 = f5Poly [~1, 0, 1]
      val (facsFF, lcFF) = MagmaRngPol.FactorizationFF (ff5, fF5)
      val () = Expect.that ("MagmaRngPol.FactorizationFF lc = 1",
        #equal f5R (lcFF, FF.one ff5Obj))
      val () = expectInt ("MagmaRngPol.FactorizationFF count = 2", 2, List.length facsFF)
      val rootsFF = MagmaRngPol.RootsFF (ff5, fF5)
      val () = expectInt ("MagmaRngPol.RootsFF count = 2", 2, List.length rootsFF)

      (* FactorizationRatFuncQ: x^2 - t^2 = (x - t)(x + t) in Q(t)[x] *)
      val fRf : R.t RF.rfrac PC.poly =
        Vector.fromList [rfQ ([0, 0, ~1], [1]), rfQ ([], [1]), rfQ ([1], [1])]
      val (facsRf, lcRf) = MagmaRngPol.FactorizationRatFuncQ fRf
      val () = expectInt ("MagmaRngPol.FactorizationRatFuncQ count = 2", 2, List.length facsRf)
      val () = Expect.that ("MagmaRngPol.FactorizationRatFuncQ lc = 1",
        #equal (#ring (RF.fieldCtx qF)) (lcRf, rfQ ([1], [1])))

      (* FactorizationPrimePower over Z/25Z: x^2 - 1 *)
      val ppRes = MagmaRngPol.FactorizationPrimePower {
        prime = z 5,
        exp = 2,
        poly = IP.fromCoeffs (Vector.fromList [z ~1, z 0, z 1])
      }
      val () = expectInt ("MagmaRngPol.FactorizationPrimePower pVal = 0", 0, #pVal ppRes)
      val () = expectInt ("MagmaRngPol.FactorizationPrimePower factors = 2", 2, List.length (#factors ppRes))

      (* FactorizationAlgClosure & RootsAlgClosure: x^2 - 2 over Qbar *)
      val ac0 = AC.init (bdg, qF)
      val (ac1, rootsAc) = MagmaRngPol.RootsAlgClosure (ac0, qPoly [~2, 0, 1])
      val () = expectInt ("MagmaRngPol.RootsAlgClosure x^2 - 2 count = 2", 2, List.length rootsAc)
      val fAc : R.t AC.elt PC.poly =
        Vector.fromList [AC.fromBase (ac1, qi ~2), AC.zero ac1, AC.one ac1]
      val (_, (facsAc, _)) = MagmaRngPol.FactorizationAlgClosure (ac1, fAc)
      val () = expectInt ("MagmaRngPol.FactorizationAlgClosure count = 2", 2, List.length facsAc)
    in
      ()
    end

  (* ---- 2. MagmaRngMPol (H25) ---- *)
  fun testMagmaRngMPol () =
    let
      val vars = Vector.fromList ["x", "y"]
      val sp = {vars = vars}
      val pQ = MagmaRngMPol.PolynomialRing (qF, vars)
      val () = expectInt ("MagmaRngMPol.Rank = 2", 2, MagmaRngMPol.Rank pQ)
      val x = MagmaRngMPol.Name (pQ, 0)
      val y = MagmaRngMPol.Name (pQ, 1)
      val f = MP.sub qR (MP.mul qR (x, x), MP.mul qR (y, y)) (* x^2 - y^2 *)
      val g = MP.sub qR (x, y)
      val () = expectInt ("MagmaRngMPol.TotalDegree = 2", 2, MagmaRngMPol.TotalDegree f)
      val () = expectInt ("MagmaRngMPol.Degree in x = 2", 2, MagmaRngMPol.Degree (f, 0))
      val () = Expect.that ("MagmaRngMPol.Derivative df/dx = 2x",
        MP.equal qR (MagmaRngMPol.Derivative (pQ, f, 0), mpQ (sp, [(2, [1, 0])])))
      val () = Expect.that ("MagmaRngMPol.Evaluate f(3, 2) = 5",
        MagmaRngMPol.Evaluate (pQ, f, Vector.fromList [qi 3, qi 2]) = qi 5)
      val (divOk, q) = MagmaRngMPol.IsDivisibleBy (pQ, f, g)
      val () = Expect.that ("MagmaRngMPol.IsDivisibleBy true",
        divOk andalso MP.equal qR (q, MP.add qR (x, y)))
      val (divNo, qZero) = MagmaRngMPol.IsDivisibleBy (pQ, f, mpQ (sp, [(1, [1, 0]), (1, [0, 0])]))
      val () = Expect.that ("MagmaRngMPol.IsDivisibleBy false",
        not divNo andalso MP.isZero qZero)
      val () = Expect.that ("MagmaRngMPol.Gcd",
        MP.equal qR (MagmaRngMPol.Gcd (pQ, f, g), g))
      val fZ = mpZ (sp, [(1, [2, 0]), (~1, [0, 2])])
      val gZ = mpZ (sp, [(1, [1, 0]), (~1, [0, 1])])
      val () = Expect.that ("MagmaRngMPol.GcdInt",
        MP.equal RC.intRingCtx (MagmaRngMPol.GcdInt (fZ, gZ), gZ)
        orelse MP.equal RC.intRingCtx (MagmaRngMPol.GcdInt (fZ, gZ), MP.neg RC.intRingCtx gZ))
      val resY = MagmaRngMPol.Resultant (pQ, mpQ (sp, [(1, [1, 0]), (~1, [0, 1])]),
                                         mpQ (sp, [(1, [1, 0]), (1, [0, 1])]), 0)
      val () = Expect.that ("MagmaRngMPol.Resultant_x(x - y, x + y) = 2y",
        MP.equal qR (resY, mpQ (sp, [(2, [0, 1])])))
      val discX = MagmaRngMPol.Discriminant (pQ, f, 0)
      val () = Expect.that ("MagmaRngMPol.Discriminant_x(x^2 - y^2) = 4y^2",
        MP.equal qR (discX, mpQ (sp, [(4, [0, 2])])))

      val (facsQ, lcQ) = MagmaRngMPol.FactorizationQ f
      val () = Expect.that ("MagmaRngMPol.FactorizationQ lc = 1", lcQ = R.one)
      val () = expectInt ("MagmaRngMPol.FactorizationQ count = 2", 2, List.length facsQ)

      val fF5 = mpF5 (sp, [(1, [2, 0]), (~1, [0, 2])])
      val (facsF5, _) = MagmaRngMPol.FactorizationFF (ff5, fF5)
      val () = expectInt ("MagmaRngMPol.FactorizationFF count = 2", 2, List.length facsF5)

      (* FactorizationAlgExtQ over Q(sqrt(2)): x^2 - 2 y^2 = (x - alpha*y)(x + alpha*y) *)
      val minPoly = RP.fromCoeffs (qPoly [~2, 0, 1])
      val extF = PC.algExtFieldCtx qF (qPoly [~2, 0, 1], "a")
      val extR = #ring extF
      val fExt = MP.fromTerms extR (sp, [
        (#one extR, mkM [2, 0]),
        (#fromInt extR (z ~2), mkM [0, 2])
      ])
      val (facsExt, _) = MagmaRngMPol.FactorizationAlgExtQ (minPoly, fExt)
      val () = expectInt ("MagmaRngMPol.FactorizationAlgExtQ count = 2", 2, List.length facsExt)
    in
      ()
    end

  (* ---- 3. MagmaRngSer (H51) ---- *)
  fun testMagmaRngSer () =
    let
      val _ = MagmaRngSer.LaurentSeriesRing (qF, 6)
      val rPuis = MagmaRngSer.PuiseuxSeriesRing (qF, 6)
      val () = expectMathError ("MagmaRngSer negative prec", MathError.Domain,
        fn () => MagmaRngSer.PuiseuxSeriesRing (qF, ~1))
      (* s = x^(1/2) + x + O(x^3) *)
      val s = PS.fromTerms qR {
        terms = [(R.one, qr (1, 2)), (R.one, R.one)],
        prec = qi 3
      }
      val () = Expect.that ("MagmaRngSer.Valuation = 1/2",
        MagmaRngSer.Valuation s = qr (1, 2))
      val () = expectInt ("MagmaRngSer.ExponentDenominator = 2",
        2, MagmaRngSer.ExponentDenominator s)
      val () = Expect.that ("MagmaRngSer.AbsolutePrecision = 3",
        MagmaRngSer.AbsolutePrecision s = qi 3)
      val () = Expect.that ("MagmaRngSer.RelativePrecision = 5/2",
        MagmaRngSer.RelativePrecision s = qr (5, 2))
      val () = Expect.that ("MagmaRngSer.Coefficient x^(1/2) = 1",
        MagmaRngSer.Coefficient (rPuis, s, qr (1, 2)) = R.one)
      val ds = MagmaRngSer.Derivative (rPuis, s)
      val () = Expect.that ("MagmaRngSer.Derivative coeff x^(-1/2) = 1/2",
        MagmaRngSer.Coefficient (rPuis, ds, qr (~1, 2)) = qr (1, 2))
      val is = MagmaRngSer.Integral (rPuis, ds)
      val () = Expect.that ("MagmaRngSer.Integral roundtrip coeff x^(1/2) = 1",
        MagmaRngSer.Coefficient (rPuis, is, qr (1, 2)) = R.one)
      (* Reversion of t = x + x^2 + O(x^5) => x - x^2 + 2x^3 - 5x^4 + O(x^5) *)
      val tSer = PS.fromTerms qR {terms = [(R.one, R.one), (R.one, qi 2)], prec = qi 5}
      fun ratRoot (c : R.t, n : int) : R.t option =
        if n = 1 then SOME c else NONE
      val revT = MagmaRngSer.Reversion (rPuis, ratRoot, tSer)
      val () = Expect.that ("MagmaRngSer.Reversion coeff x^3 = 2",
        MagmaRngSer.Coefficient (rPuis, revT, qi 3) = qi 2)

      (* Roots and Factorization of y^2 - x over AlgClosure Puiseux series *)
      val ac0 = AC.init (bdg, qF)
      val acR : R.t AC.elt RC.ring_ctx = {
        name = "Qbar", isCommutative = true, characteristic = z 0,
        zero = AC.zero ac0, one = AC.one ac0,
        isZero = fn a => #2 (AC.isZero (ac0, a)),
        equal = fn (a, b) => #2 (AC.equal (ac0, a, b)),
        compare = fn _ => EQUAL,
        toString = fn _ => "?",
        add = fn (a, b) => AC.add (ac0, a, b),
        sub = fn (a, b) => AC.sub (ac0, a, b),
        neg = fn a => AC.neg (ac0, a),
        mul = fn (a, b) => AC.mul (ac0, a, b),
        fromInt = fn k => AC.fromBase (ac0, R.fromIntInf k),
        invOpt = fn _ => NONE
      }
      val minusX = PS.fromTerms acR {terms = [(AC.neg (ac0, AC.one ac0), R.one)], prec = qi 5}
      val oneP = PS.fromTerms acR {terms = [(AC.one ac0, R.zero)], prec = qi 5}
      val zeroP = PS.zero (qi 5)
      val polyY2MinusX = Vector.fromList [minusX, zeroP, oneP]
      val (ac1, rootsP) = MagmaRngSer.Roots (ac0, polyY2MinusX, 4)
      val () = expectInt ("MagmaRngSer.Roots y^2 - x count = 2", 2, List.length rootsP)
      val (_, (facsP, _)) = MagmaRngSer.Factorization (ac1, polyY2MinusX, 4)
      val () = expectInt ("MagmaRngSer.Factorization y^2 - x count = 2", 2, List.length facsP)
    in
      ()
    end

  (* ---- 4. MagmaRngLaz (H52) ---- *)
  fun testMagmaRngLaz () =
    let
      val vars = Vector.fromList ["x", "y"]
      val sp = {vars = vars}
      val rLaz = MagmaRngLaz.LazyPowerSeriesRing (qF, vars)
      (* s(x, y) = sum x^i y^j = 1 / ((1 - x)(1 - y)) *)
      val s = MagmaRngLaz.Elt (rLaz, fn _ => R.one)
      val () = Expect.that ("MagmaRngLaz.Coefficient [2, 1] = 1",
        MagmaRngLaz.Coefficient (rLaz, s, mkM [2, 1]) = R.one)
      val h2 = MagmaRngLaz.PolynomialCoefficient (rLaz, s, 2)
      val () = Expect.that ("MagmaRngLaz.PolynomialCoefficient deg 2",
        MP.equal qR (h2, mpQ (sp, [(1, [2, 0]), (1, [1, 1]), (1, [0, 2])])))
      val tr1 = MagmaRngLaz.Truncate (s, 1)
      val () = Expect.that ("MagmaRngLaz.Truncate deg 1",
        MP.equal qR (tr1, mpQ (sp, [(1, [0, 0]), (1, [1, 0]), (1, [0, 1])])))
      val ds = MagmaRngLaz.Derivative (rLaz, s, 0)
      val () = Expect.that ("MagmaRngLaz.Derivative coeff [1, 0] = 2",
        MagmaRngLaz.Coefficient (rLaz, ds, mkM [1, 0]) = qi 2)
      val intDs = MagmaRngLaz.Integral (rLaz, ds, 0)
      val () = Expect.that ("MagmaRngLaz.Integral coeff [2, 0] = 1",
        MagmaRngLaz.Coefficient (rLaz, intDs, mkM [2, 0]) = R.one)

      (* Evaluate and Reversion on (x + x*y, y + x^2) *)
      val lx = LS.mVar qR (sp, 0)
      val ly = LS.mVar qR (sp, 1)
      val g0 = LS.mAdd qR (lx, LS.mMul qR (lx, ly))
      val g1 = LS.mAdd qR (ly, LS.mMul qR (lx, lx))
      val gs = Vector.fromList [g0, g1]
      val invGs = MagmaRngLaz.Reversion (rLaz, gs)
      val comp0 = MagmaRngLaz.Evaluate (rLaz, g0, invGs)
      val () = Expect.that ("MagmaRngLaz.Reversion + Evaluate = x mod m^4",
        MP.equal qR (MagmaRngLaz.Truncate (comp0, 3), mpQ (sp, [(1, [1, 0])])))

      (* RecursiveSeries: Catalan-like C(x, y) = 1 + x * C^2 *)
      val cat = MagmaRngLaz.RecursiveSeries (rLaz, fn c =>
        LS.mAdd qR (LS.mOne qR sp, LS.mMul qR (lx, LS.mMul qR (c, c))))
      val () = Expect.that ("MagmaRngLaz.RecursiveSeries C_3 = 5",
        MagmaRngLaz.Coefficient (rLaz, cat, mkM [3, 0]) = qi 5)
    in
      ()
    end

  (* ---- 5. MagmaRngPowAlg (H53) ---- *)
  fun testMagmaRngPowAlg () =
    let
      val vars = Vector.fromList ["x"]
      val spX = {vars = vars}
      val spXY = mkSpec ["x", "y"]
      val dom = MagmaRngPowAlg.AlgebraicPowerSeriesDomain (qF, vars)
      (* s = sqrt(1 + x): y^2 - (1 + x) = 0, initApprox = 1 *)
      val polySqrt = mpQ (spXY, [(1, [0, 2]), (~1, [1, 0]), (~1, [0, 0])])
      val s = MagmaRngPowAlg.AlgebraicPowerSeries (dom, {
        poly = polySqrt,
        initApprox = mpQ (spX, [(1, [0])]),
        initPrec = 0
      })
      val () = Expect.that ("MagmaRngPowAlg.DefiningPolynomial non-zero",
        not (MP.isZero (MagmaRngPowAlg.DefiningPolynomial s)))
      val s2 = MagmaRngPowAlg.Mul (dom, s, s)
      val onePlusX = MagmaRngPowAlg.PolyToSeries (dom, mpQ (spX, [(1, [0]), (1, [1])]))
      val () = Expect.that ("MagmaRngPowAlg.IsEqual s*s = 1 + x",
        MagmaRngPowAlg.IsEqual (dom, s2, onePlusX))
      val sSum = MagmaRngPowAlg.Add (dom, s, s)
      val expSum = MagmaRngPowAlg.Expand (dom, sSum, 2)
      (* 2 * sqrt(1 + x) = 2 + x - x^2/4 + ... *)
      val expectExp = MP.fromTerms qR (spX, [
        (qi 2, mkM [0]), (R.one, mkM [1]), (qr (~1, 4), mkM [2])
      ])
      val () = Expect.that ("MagmaRngPowAlg.Expand 2*sqrt(1+x) to deg 2",
        MP.equal qR (expSum, expectExp))
      (* Evaluate sqrt(1 + x) at x |-> 2x => sqrt(1 + 2x), whose square is 1 + 2x *)
      val sSub = MagmaRngPowAlg.Evaluate (dom, s, Vector.fromList [mpQ (spX, [(2, [1])])])
      val onePlus2x = MagmaRngPowAlg.PolyToSeries (dom, mpQ (spX, [(1, [0]), (2, [1])]))
      val () = Expect.that ("MagmaRngPowAlg.Evaluate sqrt(1+2x)^2 = 1 + 2x",
        MagmaRngPowAlg.IsEqual (dom, MagmaRngPowAlg.Mul (dom, sSub, sSub), onePlus2x))
    in
      ()
    end

  (* ---- 6. MagmaNwtnPgon (H56) ---- *)
  fun testMagmaNwtnPgon () =
    let
      val npPts = MagmaNwtnPgon.NewtonPolygonPoints [
        (R.zero, qi 2), (R.one, R.one), (qi 2, R.zero), (R.one, qi 3)
      ]
      val () = expectInt ("MagmaNwtnPgon.Vertices count = 2",
        2, List.length (MagmaNwtnPgon.Vertices npPts))
      val () = expectInt ("MagmaNwtnPgon.Faces count = 1",
        1, List.length (MagmaNwtnPgon.Faces npPts))
      val () = expectInt ("MagmaNwtnPgon.LowerFaces count = 1",
        1, List.length (MagmaNwtnPgon.LowerFaces npPts))
      val () = Expect.that ("MagmaNwtnPgon.Slopes = [~1]",
        MagmaNwtnPgon.Slopes npPts = [qi ~1])

      (* 2-adic Newton polygon of x^2 + 2x + 4: vertices (0,2), (1,1), (2,0) -> slope -1 *)
      val np2 = MagmaNwtnPgon.NewtonPolygonPrime (
        IP.fromCoeffs (Vector.fromList [z 4, z 2, z 1]), z 2)
      val () = Expect.that ("MagmaNwtnPgon.NewtonPolygonPrime slope = -1",
        MagmaNwtnPgon.Slopes np2 = [qi ~1])

      (* Cusp curve y^2 - x^3 = 0 *)
      val sp = mkSpec ["x", "y"]
      val cusp = mpQ (sp, [(1, [0, 2]), (~1, [3, 0])])
      val npCusp = MagmaNwtnPgon.NewtonPolygonBivariate (qR, {poly = cusp, xVar = 0, yVar = 1})
      val facesCusp = MagmaNwtnPgon.LowerFaces npCusp
      val () = expectInt ("MagmaNwtnPgon cusp lowerFaces = 1", 1, List.length facesCusp)
      val ffPoly = MagmaNwtnPgon.FaceFunction (qR, {
        poly = cusp, xVar = 0, yVar = 1, face = List.hd facesCusp
      })
      val () = Expect.that ("MagmaNwtnPgon.FaceFunction non-zero", PC.degree ffPoly >= 1)

      val ac0 = AC.init (bdg, qF)
      val (ac1, branches) = MagmaNwtnPgon.PuiseuxExpansion (ac0, {
        poly = cusp, xVar = 0, yVar = 1, precTerms = 4, onlyOrigin = true
      })
      val () = expectInt ("MagmaNwtnPgon.PuiseuxExpansion cusp branches = 2",
        2, List.length branches)
      val (_, places) = MagmaNwtnPgon.PuiseuxPlaces (ac1, {
        poly = cusp, xVar = 0, yVar = 1, precTerms = 4, onlyOrigin = true
      })
      val () = expectInt ("MagmaNwtnPgon.PuiseuxPlaces cusp places = 1",
        1, List.length places)
    in
      ()
    end

  (* ---- 7. MagmaGB (H115) ---- *)
  fun testMagmaGB () =
    let
      val sp = mkSpec ["x", "y"]
      val rGrev : GC.ring = {spec = sp, order = GC.GrevLex}
      val rLex : GC.ring = {spec = sp, order = GC.Lex}
      (* Zero-dim ideal <x^2 - y, y^2 - 1> *)
      val gens = [mpQ (sp, [(1, [2, 0]), (~1, [0, 1])]),
                  mpQ (sp, [(1, [0, 2]), (~1, [0, 0])])]
      fun runEng eng r =
        case MagmaGB.GroebnerBasis ({engine = eng, budget = bdg}, qF, r, gens) of
          MathError.Decided gb => gb
        | MathError.Undetermined _ => (Expect.fail "MagmaGB.GroebnerBasis undetermined"; [])
      val gbAuto = runEng MagmaGB.AutoEngine rLex
      val gbBuch = runEng MagmaGB.BuchbergerEngine rLex
      val gbF4 = runEng MagmaGB.F4Engine rLex
      val gbFglm = runEng MagmaGB.FglmEngine rLex
      val gbWalk = runEng MagmaGB.WalkEngine rLex
      val () = expectInt ("MagmaGB Auto Lex size = 2", 2, List.length gbAuto)
      val () = expectInt ("MagmaGB Buchberger Lex size = 2", 2, List.length gbBuch)
      val () = expectInt ("MagmaGB F4 Lex size = 2", 2, List.length gbF4)
      val () = expectInt ("MagmaGB Fglm Lex size = 2", 2, List.length gbFglm)
      val () = expectInt ("MagmaGB Walk Lex size = 2", 2, List.length gbWalk)

      (* HilbertEngine on homogeneous ideal <x^2 - y^2, x*y> *)
      val homGens = [mpQ (sp, [(1, [2, 0]), (~1, [0, 2])]), mpQ (sp, [(1, [1, 1])])]
      val () =
        case MagmaGB.GroebnerBasis ({engine = MagmaGB.HilbertEngine, budget = bdg}, qF, rLex, homGens) of
          MathError.Decided gbH => Expect.that ("MagmaGB HilbertEngine non-empty", List.length gbH >= 2)
        | MathError.Undetermined _ => Expect.fail "MagmaGB HilbertEngine undetermined"

      (* ChangeOrder GrevLex -> Lex *)
      val gbGrev = runEng MagmaGB.F4Engine rGrev
      val () =
        case MagmaGB.ChangeOrder (MagmaGB.defaultOptions, qF, {
               sourceRing = rGrev, sourceGb = gbGrev, targetOrder = GC.Lex
             }) of
          MathError.Decided gbCh => expectInt ("MagmaGB.ChangeOrder size = 2", 2, List.length gbCh)
        | MathError.Undetermined _ => Expect.fail "MagmaGB.ChangeOrder undetermined"

      (* NormalForm: x^2*y^2 mod <x^2 - y, y^2 - 1> = y *)
      val nf = MagmaGB.NormalForm (qF, rLex, mpQ (sp, [(1, [2, 2])]), gbAuto)
      val () = Expect.that ("MagmaGB.NormalForm x^2*y^2 = y",
        MP.equal qR (nf, mpQ (sp, [(1, [0, 1])])))

      (* GroebnerBasisZ over Z: <2x + 1, 3x + 2> => <x + 1, 1>? Wait: 3(2x+1)-2(3x+2)=-1 => unit! *)
      val gensZ = [mpZ (sp, [(2, [1, 0]), (1, [0, 0])]),
                   mpZ (sp, [(3, [1, 0]), (2, [0, 0])])]
      val () =
        case MagmaGB.GroebnerBasisZ (MagmaGB.defaultOptions, rLex, gensZ) of
          MathError.Decided gbZ =>
            Expect.that ("MagmaGB.GroebnerBasisZ unit ideal",
              List.length gbZ = 1 andalso MP.totalDegree (List.hd gbZ) = 0)
        | MathError.Undetermined _ => Expect.fail "MagmaGB.GroebnerBasisZ undetermined"

      (* EliminationIdeal: eliminate x from <x^2 - y, y^2 - 1> -> <y^2 - 1> *)
      val () =
        case MagmaGB.EliminationIdeal (MagmaGB.defaultOptions, qF, rGrev, gens, 1) of
          MathError.Decided elim =>
            Expect.that ("MagmaGB.EliminationIdeal keepFromIdx=1 is <y^2 - 1>",
              List.length elim = 1
              andalso MP.equal qR (List.hd elim, mpQ (sp, [(1, [0, 2]), (~1, [0, 0])])))
        | MathError.Undetermined _ => Expect.fail "MagmaGB.EliminationIdeal undetermined"
    in
      ()
    end

  (* ---- 8. MagmaIdeal (H116) ---- *)
  fun testMagmaIdeal () =
    let
      val sp = mkSpec ["x", "y"]
      val rGrev : GC.ring = {spec = sp, order = GC.GrevLex}
      val x = mpQ (sp, [(1, [1, 0])])
      val y = mpQ (sp, [(1, [0, 1])])
      val x2 = mpQ (sp, [(1, [2, 0])])
      val xy = mpQ (sp, [(1, [1, 1])])

      (* I = <x^2, x*y> = <x> cap <x^2, y> *)
      val idI = MagmaIdeal.Ideal (qF, rGrev, [x2, xy])
      val idX = MagmaIdeal.Ideal (qF, rGrev, [x])
      val idX2Y = MagmaIdeal.Ideal (qF, rGrev, [x2, y])
      val () =
        case MagmaIdeal.Basis (bdg, idI) of
          MathError.Decided gb => expectInt ("MagmaIdeal.Basis size = 2", 2, List.length gb)
        | MathError.Undetermined _ => Expect.fail "MagmaIdeal.Basis undetermined"
      val () = Expect.that ("MagmaIdeal.IsIn x^2 in I", MagmaIdeal.IsIn (bdg, x2, idI))
      val () = Expect.that ("MagmaIdeal.IsIn x not in I", not (MagmaIdeal.IsIn (bdg, x, idI)))

      val () =
        case MagmaIdeal.Meet (bdg, idX, idX2Y) of
          MathError.Decided m => Expect.that ("MagmaIdeal.Meet <x> cap <x^2,y> = I",
            MagmaIdeal.IsEqual (bdg, m, idI))
        | MathError.Undetermined _ => Expect.fail "MagmaIdeal.Meet undetermined"

      val () =
        case MagmaIdeal.ColonIdeal (bdg, idI, idX) of
          MathError.Decided col => Expect.that ("MagmaIdeal.ColonIdeal (I:<x>) = <x,y>",
            MagmaIdeal.IsEqual (bdg, col, MagmaIdeal.Ideal (qF, rGrev, [x, y])))
        | MathError.Undetermined _ => Expect.fail "MagmaIdeal.ColonIdeal undetermined"

      val () =
        case MagmaIdeal.Saturation (bdg, idI, idX) of
          MathError.Decided (sat, k) =>
            Expect.that ("MagmaIdeal.Saturation (I:<x>^oo) = <1>, k=2",
              k >= 1 andalso MagmaIdeal.IsIn (bdg, mpQ (sp, [(1, [0, 0])]), sat))
        | MathError.Undetermined _ => Expect.fail "MagmaIdeal.Saturation undetermined"

      val () =
        case MagmaIdeal.Dimension (bdg, idI) of
          MathError.Decided d => expectInt ("MagmaIdeal.Dimension = 1", 1, d)
        | MathError.Undetermined _ => Expect.fail "MagmaIdeal.Dimension undetermined"

      val () =
        case MagmaIdeal.HilbertSeries (bdg, idX) of
          MathError.Decided (num, denExp) =>
            Expect.that ("MagmaIdeal.HilbertSeries Q[x,y]/<x>",
              IP.degree num >= 0 andalso denExp >= 1)
        | MathError.Undetermined _ => Expect.fail "MagmaIdeal.HilbertSeries undetermined"

      val () =
        case MagmaIdeal.HilbertPolynomial (bdg, idX) of
          MathError.Decided hp => expectInt ("MagmaIdeal.HilbertPolynomial deg 0", 0, RP.degree hp)
        | MathError.Undetermined _ => Expect.fail "MagmaIdeal.HilbertPolynomial undetermined"

      val () =
        case MagmaIdeal.Radical (bdg, factorUniQ, idI) of
          MathError.Decided rad => Expect.that ("MagmaIdeal.Radical I = <x>",
            MagmaIdeal.IsEqual (bdg, rad, idX))
        | MathError.Undetermined _ => Expect.fail "MagmaIdeal.Radical undetermined"

      val () =
        case MagmaIdeal.PrimaryDecomposition (bdg, factorUniQ, idI) of
          MathError.Decided (prims, assoc) =>
            Expect.that ("MagmaIdeal.PrimaryDecomposition 2 components",
              List.length prims = 2 andalso List.length assoc = 2)
        | MathError.Undetermined _ => Expect.fail "MagmaIdeal.PrimaryDecomposition undetermined"

      (* Zero-dimensional ideal for EliminationIdeal, TriangularDecomposition, Variety, VarietyAlgClosure *)
      val idZero = MagmaIdeal.Ideal (qF, rGrev, [
        mpQ (sp, [(1, [2, 0]), (~1, [0, 0])]),
        mpQ (sp, [(1, [0, 1]), (~2, [0, 0])])
      ])
      val () =
        case MagmaIdeal.EliminationIdeal (bdg, idZero, [0]) of
          MathError.Decided el =>
            Expect.that ("MagmaIdeal.EliminationIdeal keeps y - 2",
              MagmaIdeal.IsEqual (bdg, el, MagmaIdeal.Ideal (qF, rGrev, [mpQ (sp, [(1, [0, 1]), (~2, [0, 0])])])))
        | MathError.Undetermined _ => Expect.fail "MagmaIdeal.EliminationIdeal undetermined"

      val () =
        case MagmaIdeal.TriangularDecomposition (bdg, factorUniQ, idZero) of
          MathError.Decided ts => Expect.that ("MagmaIdeal.TriangularDecomposition non-empty",
            not (List.null ts))
        | MathError.Undetermined _ => Expect.fail "MagmaIdeal.TriangularDecomposition undetermined"

      val () =
        case MagmaIdeal.Variety (bdg, factorUniQ, idZero) of
          MathError.Decided pts => expectInt ("MagmaIdeal.Variety 2 Q-points", 2, List.length pts)
        | MathError.Undetermined _ => Expect.fail "MagmaIdeal.Variety undetermined"

      val idIrr = MagmaIdeal.Ideal (qF, rGrev, [
        mpQ (sp, [(1, [2, 0]), (~2, [0, 0])]),
        mpQ (sp, [(1, [0, 1])])
      ])
      val ac0 = AC.init (bdg, qF)
      val () =
        case MagmaIdeal.VarietyAlgClosure (bdg, ac0, idIrr) of
          MathError.Decided (_, pts) =>
            expectInt ("MagmaIdeal.VarietyAlgClosure 2 Qbar-points", 2, List.length pts)
        | MathError.Undetermined _ => Expect.fail "MagmaIdeal.VarietyAlgClosure undetermined"

      (* Normalization of cusp y^2 - x^3: integral closure ~= Q[T] (1 var, 0 relations) *)
      val idCusp = MagmaIdeal.Ideal (qF, rGrev, [mpQ (sp, [(1, [0, 2]), (~1, [3, 0])])])
      val () =
        case MagmaIdeal.Normalization (bdg, factorUniQ, idCusp) of
          MathError.Decided nr =>
            Expect.that ("MagmaIdeal.Normalization cusp ~= Q[T] (1 var, 0 rels)",
              Vector.length (#vars (#spec nr)) = 1 andalso List.null (#relations nr))
        | MathError.Undetermined _ => Expect.fail "MagmaIdeal.Normalization undetermined"
    in
      ()
    end

  (* ---- 9. MagmaRngMPolLoc (H117) ---- *)
  fun testMagmaRngMPolLoc () =
    let
      val vars = Vector.fromList ["x", "y"]
      val sp = {vars = vars}
      val rLoc = MagmaRngMPolLoc.LocalPolynomialRing (qF, vars, GC.NegGrevLex)
      (* Cusp f = y^2 - x^3 has Milnor number mu = 2, Tjurina number tau = 2 *)
      val cusp = mpQ (sp, [(1, [0, 2]), (~1, [3, 0])])
      val idLoc = MagmaRngMPolLoc.Ideal (rLoc, [mpQ (sp, [(1, [1, 0]), (1, [2, 0])])])
      val () =
        case MagmaRngMPolLoc.StandardBasis (bdg, idLoc) of
          MathError.Decided sb => expectInt ("MagmaRngMPolLoc.StandardBasis size = 1", 1, List.length sb)
        | MathError.Undetermined _ => Expect.fail "MagmaRngMPolLoc.StandardBasis undetermined"
      val () = Expect.that ("MagmaRngMPolLoc.IsIn x in <x + x^2>_0",
        MagmaRngMPolLoc.IsIn (bdg, mpQ (sp, [(1, [1, 0])]), idLoc))
      val () =
        case MagmaRngMPolLoc.NormalForm (bdg, mpQ (sp, [(1, [1, 0])]), idLoc) of
          MathError.Decided nf => Expect.that ("MagmaRngMPolLoc.NormalForm = 0", MP.isZero nf)
        | MathError.Undetermined _ => Expect.fail "MagmaRngMPolLoc.NormalForm undetermined"
      val () =
        case MagmaRngMPolLoc.Dimension (bdg, idLoc) of
          MathError.Decided d => expectInt ("MagmaRngMPolLoc.Dimension = 1", 1, d)
        | MathError.Undetermined _ => Expect.fail "MagmaRngMPolLoc.Dimension undetermined"
      val () =
        case MagmaRngMPolLoc.MilnorNumber (bdg, rLoc, cusp) of
          MathError.Decided (SOME mu) => expectInt ("MagmaRngMPolLoc.MilnorNumber cusp = 2", 2, mu)
        | _ => Expect.fail "MagmaRngMPolLoc.MilnorNumber cusp failed"
      val () =
        case MagmaRngMPolLoc.TjurinaNumber (bdg, rLoc, cusp) of
          MathError.Decided (SOME tau) => expectInt ("MagmaRngMPolLoc.TjurinaNumber cusp = 2", 2, tau)
        | _ => Expect.fail "MagmaRngMPolLoc.TjurinaNumber cusp failed"
    in
      ()
    end

  (* ---- 10. MagmaAlgAff (H118) ---- *)
  fun testMagmaAlgAff () =
    let
      val sp = mkSpec ["x", "y"]
      val rGrev : GC.ring = {spec = sp, order = GC.GrevLex}
      val rels = [mpQ (sp, [(1, [2, 0]), (~2, [0, 0])]),
                  mpQ (sp, [(1, [0, 1]), (~1, [1, 0])])] (* Q[x, y] / <x^2 - 2, y - x> ~= Q(sqrt(2)) *)
      val alg =
        case MagmaAlgAff.AffineAlgebra (bdg, qF, rGrev, rels) of
          MathError.Decided a => a
        | MathError.Undetermined _ => (Expect.fail "MagmaAlgAff.AffineAlgebra undetermined"; raise Fail "unreachable")
      val () = expectInt ("MagmaAlgAff.Dimension = 0", 0, MagmaAlgAff.Dimension alg)
      val () = Expect.that ("MagmaAlgAff.IsFiniteDimensional", MagmaAlgAff.IsFiniteDimensional alg)
      val () =
        case MagmaAlgAff.VectorSpaceBasis alg of
          SOME vs => expectInt ("MagmaAlgAff.VectorSpaceBasis dim = 2", 2, Vector.length vs)
        | NONE => Expect.fail "MagmaAlgAff.VectorSpaceBasis NONE"
      (* Under GrevLex (x > y), <x^2 - 2, y - x> reduces x to y with y^2 = 2 *)
      val ex = MagmaAlgAff.Elt (alg, mpQ (sp, [(1, [1, 0])]))
      val () = Expect.that ("MagmaAlgAff.NormalForm x = y",
        MP.equal qR (MagmaAlgAff.NormalForm ex, mpQ (sp, [(1, [0, 1])])))
      val () =
        case MagmaAlgAff.RepresentationMatrix (alg, ex) of
          SOME m => expectInt ("MagmaAlgAff.RepresentationMatrix 2x2", 2, Vector.length m)
        | NONE => Expect.fail "MagmaAlgAff.RepresentationMatrix NONE"
      val () =
        case MagmaAlgAff.MinimalPolynomial (alg, ex) of
          SOME mp => Expect.that ("MagmaAlgAff.MinimalPolynomial = t^2 - 2",
            polyEq qR (mp, qPoly [~2, 0, 1]))
        | NONE => Expect.fail "MagmaAlgAff.MinimalPolynomial NONE"

      (* Homomorphism: x |-> -y, y |-> -y (Galois conjugation on Q(sqrt(2))) *)
      val negY = MagmaAlgAff.Elt (alg, mpQ (sp, [(~1, [0, 1])]))
      val h = MagmaAlgAff.Hom (alg, alg, Vector.fromList [negY, negY])
      val () =
        case #applyOpt (#map h) ex of
          SOME img => Expect.that ("MagmaAlgAff.Hom(x) = -y",
            MP.equal qR (MagmaAlgAff.NormalForm img, mpQ (sp, [(~1, [0, 1])])))
        | NONE => Expect.fail "MagmaAlgAff.Hom returned NONE"

      (* NoetherNormalisation on hyperbola Q[x, y] / <x*y - 1> *)
      val hyp =
        case MagmaAlgAff.AffineAlgebra (bdg, qF, rGrev, [mpQ (sp, [(1, [1, 1]), (~1, [0, 0])])]) of
          MathError.Decided a => a
        | MathError.Undetermined _ => (Expect.fail "MagmaAlgAff hyperbola undetermined"; raise Fail "unreachable")
      val () =
        case MagmaAlgAff.NoetherNormalisation (bdg, Random.fromSeed 0w42, hyp) of
          MathError.Decided (nn, _) =>
            expectInt ("MagmaAlgAff.NoetherNormalisation freeVars = 1", 1, List.length (#freeVars nn))
        | MathError.Undetermined _ => Expect.fail "MagmaAlgAff.NoetherNormalisation undetermined"
    in
      ()
    end

  (* ---- 11. MagmaPMod (H119) ---- *)
  fun testMagmaPMod () =
    let
      val vars = Vector.fromList ["x", "y"]
      val sp = {vars = vars}
      val f1 = MagmaPMod.FreeModule (qF, vars, Vector.fromList [0])
      val vx = Vector.fromList [mpQ (sp, [(1, [1, 0])])]
      val vy = Vector.fromList [mpQ (sp, [(1, [0, 1])])]
      val subM = MagmaPMod.Submodule (f1, [vx, vy])
      val kMod = MagmaPMod.QuotientModule (f1, [vx, vy]) (* residue field k = Q[x,y]/<x,y> *)

      val () =
        case MagmaPMod.SyzygyModule (bdg, subM) of
          MathError.Decided _ => Expect.that ("MagmaPMod.SyzygyModule decided", true)
        | MathError.Undetermined _ => Expect.fail "MagmaPMod.SyzygyModule undetermined"
      val () =
        case MagmaPMod.MinimalFreeResolution (bdg, kMod) of
          MathError.Decided res =>
            Expect.that ("MagmaPMod.MinimalFreeResolution Koszul ranks [1,2,1]",
              #isMinimal res andalso #ranks res = Vector.fromList [1, 2, 1])
        | MathError.Undetermined _ => Expect.fail "MagmaPMod.MinimalFreeResolution undetermined"
      val () =
        case MagmaPMod.BettiTable (bdg, kMod) of
          MathError.Decided bt => expectInt ("MagmaPMod.BettiTable maxHomDeg = 2", 2, #maxHomDeg bt)
        | MathError.Undetermined _ => Expect.fail "MagmaPMod.BettiTable undetermined"
      val () =
        case MagmaPMod.Regularity (bdg, kMod) of
          MathError.Decided reg => expectInt ("MagmaPMod.Regularity k = 0", 0, reg)
        | MathError.Undetermined _ => Expect.fail "MagmaPMod.Regularity undetermined"
      val () =
        case MagmaPMod.HomologicalDimension (bdg, kMod) of
          MathError.Decided pd => expectInt ("MagmaPMod.HomologicalDimension k = 2", 2, pd)
        | MathError.Undetermined _ => Expect.fail "MagmaPMod.HomologicalDimension undetermined"
      val () =
        case MagmaPMod.Depth (bdg, kMod) of
          MathError.Decided dp => expectInt ("MagmaPMod.Depth k = 0", 0, dp)
        | MathError.Undetermined _ => Expect.fail "MagmaPMod.Depth undetermined"
      val () =
        case MagmaPMod.Hom (bdg, kMod, kMod) of
          MathError.Decided _ => Expect.that ("MagmaPMod.Hom(k, k) decided", true)
        | MathError.Undetermined _ => Expect.fail "MagmaPMod.Hom undetermined"
      val () =
        case MagmaPMod.Ext (bdg, 2, kMod, f1) of
          MathError.Decided _ => Expect.that ("MagmaPMod.Ext^2(k, P) decided", true)
        | MathError.Undetermined _ => Expect.fail "MagmaPMod.Ext undetermined"
      val () =
        case MagmaPMod.Tor (bdg, 1, kMod, kMod) of
          MathError.Decided _ => Expect.that ("MagmaPMod.Tor_1(k, k) decided", true)
        | MathError.Undetermined _ => Expect.fail "MagmaPMod.Tor undetermined"
      val () =
        case MagmaPMod.Annihilator (bdg, kMod) of
          MathError.Decided ann => expectInt ("MagmaPMod.Annihilator k has 2 gens", 2, List.length ann)
        | MathError.Undetermined _ => Expect.fail "MagmaPMod.Annihilator undetermined"
      val () =
        case MagmaPMod.FittingIdeal (bdg, kMod, 0) of
          MathError.Decided fitt => expectInt ("MagmaPMod.FittingIdeal Fitt_0(k) has 2 gens", 2, List.length fitt)
        | MathError.Undetermined _ => Expect.fail "MagmaPMod.FittingIdeal undetermined"
    in
      ()
    end

  (* ---- 12. MagmaRngInvar (H120) ---- *)
  fun testMagmaRngInvar () =
    let
      (* S_3 permutation group on Q[x, y, z] *)
      val vars3 = Vector.fromList ["x", "y", "z"]
      val sp3 = {vars = vars3}
      val irS3 = MagmaRngInvar.InvariantRingPerm (qF, vars3, [
        Perm.fromCycles (3, [[1, 2]]),
        Perm.fromCycles (3, [[1, 2, 3]])
      ])
      val e1 = mpQ (sp3, [(1, [1, 0, 0]), (1, [0, 1, 0]), (1, [0, 0, 1])])
      val () = Expect.that ("MagmaRngInvar.IsInvariant e1", MagmaRngInvar.IsInvariant (irS3, e1))
      val () = Expect.that ("MagmaRngInvar.IsInvariant x false",
        not (MagmaRngInvar.IsInvariant (irS3, mpQ (sp3, [(1, [1, 0, 0])]))))
      val () =
        case MagmaRngInvar.MolienSeries (bdg, irS3) of
          MathError.Decided ms =>
            Expect.that ("MagmaRngInvar.MolienSeries S_3 decided",
              PC.degree (RF.denominator ms) >= 1)
        | MathError.Undetermined _ => Expect.fail "MagmaRngInvar.MolienSeries undetermined"
      val () =
        case MagmaRngInvar.ReynoldsOperator (bdg, irS3, mpQ (sp3, [(3, [1, 0, 0])])) of
          MathError.Decided rf => Expect.that ("MagmaRngInvar.ReynoldsOperator(3x) = x+y+z",
            MP.equal qR (rf, e1))
        | MathError.Undetermined _ => Expect.fail "MagmaRngInvar.ReynoldsOperator undetermined"
      val () =
        case MagmaRngInvar.InvariantsOfDegree (bdg, irS3, 2) of
          MathError.Decided invs2 => expectInt ("MagmaRngInvar.InvariantsOfDegree(S_3, 2) = 2", 2, List.length invs2)
        | MathError.Undetermined _ => Expect.fail "MagmaRngInvar.InvariantsOfDegree undetermined"

      (* Cyclic C_2 = <-I_2> matrix group on Q[x, y]: primaries x^2, y^2; secondaries [1, xy] *)
      val vars2 = Vector.fromList ["x", "y"]
      val negI : R.t MatCtx.mat = Vector.fromList [
        Vector.fromList [qi ~1, R.zero],
        Vector.fromList [R.zero, qi ~1]
      ]
      val irC2 = MagmaRngInvar.InvariantRingMatrix (qF, vars2, [negI])
      val prims =
        case MagmaRngInvar.PrimaryInvariants (bdg, irC2) of
          MathError.Decided ps => ps
        | MathError.Undetermined _ => (Expect.fail "MagmaRngInvar.PrimaryInvariants undetermined"; [])
      val () = expectInt ("MagmaRngInvar.PrimaryInvariants C_2 count = 2", 2, List.length prims)
      val () =
        case MagmaRngInvar.SecondaryInvariants (bdg, irC2, prims) of
          MathError.Decided (secs, irrSecs) =>
            Expect.that ("MagmaRngInvar.SecondaryInvariants C_2 = 2, irr = 1",
              List.length secs = 2 andalso List.length irrSecs = 1)
        | MathError.Undetermined _ => Expect.fail "MagmaRngInvar.SecondaryInvariants undetermined"
      val () =
        case MagmaRngInvar.FundamentalInvariants (bdg, irC2) of
          MathError.Decided fs => expectInt ("MagmaRngInvar.FundamentalInvariants C_2 = 3", 3, List.length fs)
        | MathError.Undetermined _ => Expect.fail "MagmaRngInvar.FundamentalInvariants undetermined"

      (* Multiplicative torus G_m with weights [1, -1] on Q[x, y]: invariant ring Q[xy] *)
      val irTorus = MagmaRngInvar.InvariantRingTorus (qF, vars2,
        Vector.fromList [Vector.fromList [z 1, z ~1]])
      val () =
        case MagmaRngInvar.DerksenIdeal (bdg, irTorus) of
          MathError.Decided di => Expect.that ("MagmaRngInvar.DerksenIdeal torus non-empty",
            not (List.null di))
        | MathError.Undetermined _ => Expect.fail "MagmaRngInvar.DerksenIdeal undetermined"
      val () =
        case MagmaRngInvar.FundamentalInvariants (bdg, irTorus) of
          MathError.Decided fs => expectInt ("MagmaRngInvar.FundamentalInvariants torus = 1", 1, List.length fs)
        | MathError.Undetermined _ => Expect.fail "MagmaRngInvar.FundamentalInvariants torus undetermined"
    in
      ()
    end

  (* ---- 13. MagmaRngDiff (H121) ---- *)
  fun testMagmaRngDiff () =
    let
      val df = MagmaRngDiff.RationalDifferentialField qF
      val rf0 = rfQ ([], [1])
      val rf1 = rfQ ([1], [1])
      val rfT = rfQ ([0, 1], [1])
      (* L1 = D - 1/t (solution y = t), L2 = D - 2/t (solution y = t^2) *)
      val l1 = MagmaRngDiff.DifferentialOperator (df, Vector.fromList [rfQ ([~1], [0, 1]), rf1])
      val l2 = MagmaRngDiff.DifferentialOperator (df, Vector.fromList [rfQ ([~2], [0, 1]), rf1])
      val () = expectInt ("MagmaRngDiff.Order l1 = 1", 1, MagmaRngDiff.Order l1)
      val g = MagmaRngDiff.GreatestCommonRightDivisor (df, l1, l2)
      val () = expectInt ("MagmaRngDiff.GCRD coprime order = 0", 0, MagmaRngDiff.Order g)
      val lclm = MagmaRngDiff.LeastCommonLeftMultiple (df, l1, l2)
      val () = expectInt ("MagmaRngDiff.LCLM order = 2", 2, MagmaRngDiff.Order lclm)
      val adj = MagmaRngDiff.Adjoint (df, l1)
      val () = expectInt ("MagmaRngDiff.Adjoint order = 1", 1, MagmaRngDiff.Order adj)

      val () =
        case MagmaRngDiff.SymmetricPower (bdg, df, lclm, 2) of
          MathError.Decided sym2 => Expect.that ("MagmaRngDiff.SymmetricPower order <= 3",
            MagmaRngDiff.Order sym2 >= 1 andalso MagmaRngDiff.Order sym2 <= 3)
        | MathError.Undetermined _ => Expect.fail "MagmaRngDiff.SymmetricPower undetermined"

      val () =
        case MagmaRngDiff.ExteriorPower (bdg, df, lclm, 2) of
          MathError.Decided ext2 => expectInt ("MagmaRngDiff.ExteriorPower order = 1", 1, MagmaRngDiff.Order ext2)
        | MathError.Undetermined _ => Expect.fail "MagmaRngDiff.ExteriorPower undetermined"

      (* IndicialPolynomial of Euler operator t^2 D^2 - 2t D + 2 = (t D - 1)(t D - 2)?
         Wait: L = lclm(D - 1/t, D - 2/t) has solutions t, t^2 => indicial roots 1, 2! *)
      val ind = MagmaRngDiff.IndicialPolynomial (qF, lclm, SOME R.zero)
      val () = expectInt ("MagmaRngDiff.IndicialPolynomial deg = 2", 2, PC.degree ind)
      val () = Expect.that ("MagmaRngDiff.IndicialPolynomial roots 1 and 2",
        PC.eval qR (ind, R.one) = R.zero andalso PC.eval qR (ind, qi 2) = R.zero)

      val () =
        case MagmaRngDiff.RationalSolutions (bdg, qF, lclm) of
          MathError.Decided sols => expectInt ("MagmaRngDiff.RationalSolutions dim = 2", 2, List.length sols)
        | MathError.Undetermined _ => Expect.fail "MagmaRngDiff.RationalSolutions undetermined"

      val () =
        case MagmaRngDiff.Factorisation (bdg, qF, lclm) of
          MathError.Decided (facs, _) =>
            expectInt ("MagmaRngDiff.Factorisation count = 2", 2, List.length facs)
        | MathError.Undetermined _ => Expect.fail "MagmaRngDiff.Factorisation undetermined"

      (* FormalSolutionData on t D - 1 at t = 0 *)
      val opEuler1 = MagmaRngDiff.DifferentialOperator (df, Vector.fromList [rfQ ([~1], [1]), rfT])
      val ac0 = AC.init (bdg, qF)
      val () =
        case MagmaRngDiff.FormalSolutionData (bdg, ac0, opEuler1, SOME R.zero, 4) of
          MathError.Decided (_, sols) =>
            expectInt ("MagmaRngDiff.FormalSolutionData count = 1", 1, List.length sols)
        | MathError.Undetermined _ => Expect.fail "MagmaRngDiff.FormalSolutionData undetermined"

      val _ = rf0
    in
      ()
    end

  val tests =
    Test.describe "compat/magma/commalg"
      [Test.it "H24-MagmaRngPol" testMagmaRngPol,
       Test.it "H25-MagmaRngMPol" testMagmaRngMPol,
       Test.it "H51-MagmaRngSer" testMagmaRngSer,
       Test.it "H52-MagmaRngLaz" testMagmaRngLaz,
       Test.it "H53-MagmaRngPowAlg" testMagmaRngPowAlg,
       Test.it "H56-MagmaNwtnPgon" testMagmaNwtnPgon,
       Test.it "H115-MagmaGB" testMagmaGB,
       Test.it "H116-MagmaIdeal" testMagmaIdeal,
       Test.it "H117-MagmaRngMPolLoc" testMagmaRngMPolLoc,
       Test.it "H118-MagmaAlgAff" testMagmaAlgAff,
       Test.it "H119-MagmaPMod" testMagmaPMod,
       Test.it "H120-MagmaRngInvar" testMagmaRngInvar,
       Test.it "H121-MagmaRngDiff" testMagmaRngDiff]
end

structure CommAlgCompatTestMain =
  Main (struct val name = "compat/magma/commalg" val tests = CommAlgCompatTest.tests end)
val () = CommAlgCompatTestMain.main ()
