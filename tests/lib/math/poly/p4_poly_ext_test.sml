(* libraries: test/unit rational math/algebra math/nt math/realinf math/poly *)
(* Pillar 4 P4.M1 black-box acceptance tests:
   PolyCtx extensions, PolyFactor over K(t), Z/p^k Z, Q(alpha), and AlgClosure,
   and MPoly Zippel/EEZ/PRS GCD, exactDiv, multivariate resultants & discriminants,
   multivariate factorization over Q, F_q, and Q(alpha), and MPoly.ringCtx. *)

structure P4PolyExtTest =
struct
  structure R = Rational
  structure RC = RingCtx
  structure FF = FiniteField
  structure AC = AlgClosure
  structure IP = IntPoly
  structure RP = RatPoly
  structure PC = PolyCtx
  structure RF = RatFunc
  structure PF = PolyFactor
  structure MP = MPoly

  val check = Expect.that
  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun qi (n : int) : R.t = R.fromIntInf (z n)
  fun q (n : int, d : int) : R.t = R.make (z n, z d)

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    Expect.raises (label, fn MathError.Error {kind, ...} => kind = expected | _ => false, f)

  fun ip (cs : int list) : IP.t = IP.fromCoeffs (Vector.fromList (List.map z cs))
  fun rp (cs : int list) : RP.t = RP.fromCoeffs (Vector.fromList (List.map qi cs))

  fun testPolyCtxAndFactorExtensions () =
    let
      val qCtx = RC.ratFieldCtx
      val qR = #ring qCtx
      (* PolyCtx lcm, exactDiv, compose, factorSqfField, algExtFieldCtx *)
      val p1 = Vector.fromList [qi ~1, qi 0, qi 1] (* x^2 - 1 *)
      val p2 = Vector.fromList [qi 1, qi ~2, qi 1] (* (x - 1)^2 *)
      val l = PC.lcm qCtx (p1, p2)
      (* lcm = (x + 1)(x - 1)^2 = x^3 - x^2 - x + 1 *)
      val expectedL = Vector.fromList [qi 1, qi ~1, qi ~1, qi 1]
      val () = check ("PolyCtx.lcm", l = expectedL)
      val () = check ("PolyCtx.exactDiv exact",
        case PC.exactDiv qCtx (l, p1) of
          SOME qv => qv = Vector.fromList [qi ~1, qi 1]
        | NONE => false)
      val () = check ("PolyCtx.exactDiv non-exact",
        not (Option.isSome (PC.exactDiv qCtx (p1, p2))))
      val sqf = PC.factorSqfField qCtx (PC.mul qR (p1, p2))
      val () = check ("PolyCtx.factorSqfField reconstructs",
        let
          val prod = List.foldl (fn ((g, e), acc) =>
            let
              fun powP (b, k, a) = if k <= 0 then a else powP (b, k - 1, PC.mul qR (a, b))
            in powP (g, e, acc) end) (Vector.fromList [qi 1]) sqf
        in
          prod = PC.makeMonic qCtx (PC.mul qR (p1, p2))
        end)

      (* Factor over Q(t)[x]: x^2 - t^2 = (x - t)(x + t) and (t+1) x^2 - (t^3 + t^2) = (t+1)(x - t)(x + t) *)
      val ktCtx = RF.fieldCtx qCtx
      val ktR = #ring ktCtx
      val oneQ = Vector.fromList [qi 1]
      val tQ = Vector.fromList [qi 0, qi 1]
      val tPlus1Q = Vector.fromList [qi 1, qi 1]
      val t2Q = Vector.fromList [qi 0, qi 0, qi 1]
      val rf1 = RF.make qCtx (oneQ, oneQ)
      val rfT = RF.make qCtx (tQ, oneQ)
      val rfNegT2 = RF.make qCtx (Vector.fromList [qi 0, qi 0, qi ~1], oneQ)
      val rfZero = RF.make qCtx (Vector.fromList [], oneQ)
      val rfRatio = RF.make qCtx (tPlus1Q, t2Q) (* (t+1)/t^2 *)
      val polyKt = Vector.fromList [RF.mul qCtx (rfRatio, rfNegT2), rfZero, rfRatio]
      (* polyKt = ((t+1)/t^2) * (x^2 - t^2) *)
      val (lcKt, facsKt) = PF.factorRatFuncQ polyKt
      val () = check ("factorRatFuncQ lead coeff", #equal ktR (lcKt, rfRatio))
      val () = check ("factorRatFuncQ 2 linear factors", List.length facsKt = 2)
      val prodKt =
        List.foldl (fn ((g, e), acc) =>
          let fun powG (k, a) = if k <= 0 then a else powG (k - 1, PC.mul ktR (a, g))
          in powG (e, acc) end)
          (Vector.fromList [lcKt]) facsKt
      val () = check ("factorRatFuncQ exact product",
        PC.degree prodKt = 2
        andalso #equal ktR (Vector.sub (prodKt, 0), Vector.sub (polyKt, 0))
        andalso #equal ktR (Vector.sub (prodKt, 1), Vector.sub (polyKt, 1))
        andalso #equal ktR (Vector.sub (prodKt, 2), Vector.sub (polyKt, 2)))

      (* Factor over F_5(t)[x]: x^2 - t^2 - 2*t - 1 = (x - t - 1)(x + t + 1) *)
      val f5 = FF.init (z 5, 1)
      val f5Ff = FF.finiteFieldCtx f5
      val f5F = #field f5Ff
      val f5R = #ring f5F
      val f5tCtx = RF.fieldCtx f5F
      val f5tR = #ring f5tCtx
      val oneF5 = Vector.fromList [FF.one f5]
      val negSq = Vector.fromList [FF.ofInt (f5, z 4), FF.ofInt (f5, z 3), FF.ofInt (f5, z 4)] (* -(t+1)^2 mod 5 *)
      val polyF5t = Vector.fromList [
        RF.make f5F (negSq, oneF5),
        RF.make f5F (Vector.fromList [], oneF5),
        RF.make f5F (oneF5, oneF5)
      ]
      val (lcF5t, facsF5t) = PF.factorRatFuncFiniteField f5Ff polyF5t
      val () = check ("factorRatFuncFiniteField 2 linear factors", List.length facsF5t = 2)
      val prodF5t =
        List.foldl (fn ((g, _), acc) => PC.mul f5tR (acc, g)) (Vector.fromList [lcF5t]) facsF5t
      val () = check ("factorRatFuncFiniteField exact product",
        #equal f5tR (Vector.sub (prodF5t, 0), Vector.sub (polyF5t, 0))
        andalso #equal f5tR (Vector.sub (prodF5t, 2), Vector.sub (polyF5t, 2)))

      (* Local ring (Z/p^k Z)[x] Hensel factorization *)
      (* 1. Separable: x^2 - 1 mod 5^3 = (x - 1)(x + 1) mod 125 *)
      val pp1 = PF.factorModPrimePower {prime = z 5, exp = 3, poly = ip [~1, 0, 1]}
      val () = check ("Z/125Z x^2-1 pVal=0", #pVal pp1 = 0)
      val () = check ("Z/125Z x^2-1 2 factors", List.length (#factors pp1) = 2)
      val prod125 =
        let
          val m125 = z 125
          fun modP p = IP.fromCoeffs (Vector.map (fn c => IntInf.mod (c, m125)) (IP.toCoeffs p))
        in
          List.foldl (fn ((g, e), acc) =>
            let fun pw (k, a) = if k <= 0 then a else pw (k - 1, modP (IP.mul (a, g)))
            in pw (e, acc) end) (#unitPoly pp1) (#factors pp1)
        end
      val () = check ("Z/125Z x^2-1 exact product mod 125",
        prod125 = IP.fromCoeffs (Vector.fromList [z 124, z 0, z 1]))

      (* 2. Non-monic Weierstrass preparation: (1 + 5x)(x^2 + 2) mod 25 *)
      val nonMonic = IP.mul (ip [1, 5], ip [2, 0, 1])
      val pp2 = PF.factorModPrimePower {prime = z 5, exp = 2, poly = nonMonic}
      val () = check ("Z/25Z non-monic Weierstrass pVal=0", #pVal pp2 = 0)
      val () = check ("Z/25Z non-monic Weierstrass unitPoly deg 1", IP.degree (#unitPoly pp2) = 1)
      val prod25 =
        let
          val m25 = z 25
          fun modP p = IP.fromCoeffs (Vector.map (fn c => IntInf.mod (c, m25)) (IP.toCoeffs p))
        in
          List.foldl (fn ((g, _), acc) => modP (IP.mul (acc, g))) (#unitPoly pp2) (#factors pp2)
        end
      val () = check ("Z/25Z non-monic exact reconstruction",
        prod25 = IP.fromCoeffs (Vector.map (fn c => IntInf.mod (c, z 25)) (IP.toCoeffs nonMonic)))

      (* 3. Perfect square mod 7^2: (x - 3)^2 mod 49 *)
      val sq49 = IP.mul (ip [~3, 1], ip [~3, 1])
      val pp3 = PF.factorModPrimePower {prime = z 7, exp = 2, poly = sq49}
      val () = check ("Z/49Z perfect square detected with mult 2",
        case #factors pp3 of [(g, 2)] => g = ip [46, 1] | _ => false)

      (* 4. Eisenstein irreducible mod 5^2: x^2 - 5 mod 25 *)
      val eis25 = ip [~5, 0, 1]
      val pp4 = PF.factorModPrimePower {prime = z 5, exp = 2, poly = eis25}
      val () = check ("Z/25Z Eisenstein irreducible stays degree 2",
        case #factors pp4 of [(g, 1)] => IP.degree g = 2 | _ => false)

      (* 5. Trager factorization over Q(sqrt(2)): x^4 - 4 = (x^2 - 2)(x^2 + 2) = (x - a)(x + a)(x^2 + 2) *)
      val minSqrt2 = rp [~2, 0, 1]
      val extF = PC.algExtFieldCtx qCtx (RP.toCoeffs minSqrt2, "a")
      val extR = #ring extF
      val fOverSqrt2 = Vector.fromList [
        Vector.fromList [qi ~4], Vector.fromList [], Vector.fromList [], Vector.fromList [], Vector.fromList [qi 1]
      ]
      val (lcExt, facsExt) = PF.factorAlgExtQ (minSqrt2, fOverSqrt2)
      val () = check ("Trager Q(sqrt(2)) splits x^4-4 into 3 factors", List.length facsExt = 3)
      val prodExt =
        List.foldl (fn ((g, e), acc) =>
          let fun pw (k, a) = if k <= 0 then a else pw (k - 1, PC.mul extR (a, g))
          in pw (e, acc) end) (Vector.fromList [lcExt]) facsExt
      val () = check ("Trager Q(sqrt(2)) exact product",
        PC.degree prodExt = 4
        andalso #equal extR (Vector.sub (prodExt, 0), Vector.fromList [qi ~4])
        andalso #equal extR (Vector.sub (prodExt, 4), Vector.fromList [qi 1]))

      (* 6. AlgClosure splitting & factorization *)
      val ac0 = AC.init (MathBudget.default, qCtx)
      val (ac1, (lcAc, rootMults)) = PF.splitAlgClosure (ac0, Vector.fromList [qi ~2, qi 0, qi 1])
      val () = check ("splitAlgClosure x^2-2 has 2 roots", List.length rootMults = 2)
      val () = check ("splitAlgClosure roots satisfy r^2 = 2",
        List.all (fn (rt, m) =>
          m = 1 andalso
          #2 (AC.equal (ac1, AC.mul (ac1, rt, rt), AC.fromBase (ac1, qi 2)))) rootMults)
      val (ac2, (_, linFacs)) = PF.factorAlgClosure (ac1,
        Vector.fromList [AC.fromBase (ac1, qi ~2), AC.zero ac1, AC.one ac1])
      val () = check ("factorAlgClosure produces 2 linear factors", List.length linFacs = 2)
      val _ = (ac2, lcAc)
    in
      ()
    end

  fun testMPolyGcdResultantAndFactoring () =
    let
      val zR = RC.intRingCtx
      val qF = RC.ratFieldCtx
      val qR = #ring qF
      val sp3 : MP.ring_spec = {vars = Vector.fromList ["x", "y", "z"]}
      val xZ = MP.var zR (sp3, 0)
      val yZ = MP.var zR (sp3, 1)
      val zZ = MP.var zR (sp3, 2)
      fun cZ n = MP.const zR (sp3, z n)

      (* Zippel sparse modular GCD over Z[x, y, z] *)
      val gTrue = MP.add zR (MP.add zR (MP.mul zR (xZ, yZ), MP.mul zR (cZ 2, zZ)), cZ ~3) (* x*y + 2*z - 3 *)
      val aFac = MP.add zR (MP.add zR (MP.pow zR (xZ, 2), MP.mul zR (cZ ~5, yZ)), zZ)
      val bFac = MP.add zR (MP.add zR (MP.mul zR (cZ 3, xZ), MP.pow zR (yZ, 2)), cZ 7)
      val aPoly = MP.mul zR (MP.scale zR (z 6, gTrue), aFac)
      val bPoly = MP.mul zR (MP.scale zR (z 10, gTrue), bFac)
      val gComp = MP.gcdInt (aPoly, bPoly)
      val () = check ("Zippel gcdInt exact 3-var match",
        MP.equal zR (gComp, MP.scale zR (z 2, gTrue)))
      val () = check ("Zippel gcdInt coprime = 1",
        MP.equal zR (MP.gcdInt (aFac, bFac), cZ 1))
      val () = check ("exactDivInt exact",
        case MP.exactDivInt (aPoly, gTrue) of
          SOME qP => MP.equal zR (qP, MP.scale zR (z 6, aFac))
        | NONE => false)
      val () = check ("exactDivInt non-exact",
        not (Option.isSome (MP.exactDivInt (aPoly, bFac))))

      (* Multivariate Resultant & Discriminant over Z and Q *)
      (* Disc_x(a*x^2 + b*x + c) = b^2 - 4*a*c *)
      val spQuad : MP.ring_spec = {vars = Vector.fromList ["x", "a", "b", "c"]}
      val xq = MP.var zR (spQuad, 0)
      val aq = MP.var zR (spQuad, 1)
      val bq = MP.var zR (spQuad, 2)
      val cq = MP.var zR (spQuad, 3)
      val quad = MP.add zR (MP.add zR (MP.mul zR (aq, MP.pow zR (xq, 2)), MP.mul zR (bq, xq)), cq)
      val discQuad = MP.discriminantInt (quad, 0)
      val expectedDisc = MP.sub zR (MP.pow zR (bq, 2), MP.scale zR (z 4, MP.mul zR (aq, cq)))
      val () = check ("discriminantInt quadratic = b^2 - 4ac", MP.equal zR (discQuad, expectedDisc))

      (* Res_x(x^2 + y, x^2 - y) = 4*y^2 *)
      val sp2 : MP.ring_spec = {vars = Vector.fromList ["x", "y"]}
      val x2 = MP.var qR (sp2, 0)
      val y2 = MP.var qR (sp2, 1)
      val resXY = MP.resultantField qF (MP.add qR (MP.pow qR (x2, 2), y2),
                                        MP.sub qR (MP.pow qR (x2, 2), y2), 0)
      val () = check ("resultantField Res_x(x^2+y, x^2-y) = 4y^2",
        MP.equal qR (resXY, MP.scale qR (qi 4, MP.pow qR (y2, 2))))

      (* Factor over Q[x, y]: (1/2)*(x^2 - y^2)*(x + 2y) *)
      val fQ = MP.scale qR (q (1, 2),
        MP.mul qR (MP.sub qR (MP.pow qR (x2, 2), MP.pow qR (y2, 2)),
                   MP.add qR (x2, MP.scale qR (qi 2, y2))))
      val (lcQ, facsQ) = MP.factorRat fQ
      val () = check ("factorRat splits into 3 linear factors", List.length facsQ = 3)
      val prodQ = List.foldl (fn ((g, e), acc) => MP.mul qR (acc, MP.pow qR (g, e)))
                    (MP.const qR (sp2, lcQ)) facsQ
      val () = check ("factorRat exact reconstruction", MP.equal qR (prodQ, fQ))

      (* Multivariate GCD & factorization over F_13 (EEZ-GCD path) *)
      val f13 = FF.init (z 13, 1)
      val f13Ff = FF.finiteFieldCtx f13
      val f13R = #ring (#field f13Ff)
      val x13 = MP.var f13R (sp2, 0)
      val y13 = MP.var f13R (sp2, 1)
      val g13 = MP.add f13R (MP.pow f13R (x13, 2), MP.add f13R (MP.mul f13R (x13, y13), MP.const f13R (sp2, FF.ofInt (f13, z 3))))
      val p13A = MP.mul f13R (g13, MP.sub f13R (x13, y13))
      val p13B = MP.mul f13R (g13, MP.add f13R (x13, MP.scale f13R (FF.ofInt (f13, z 2), y13)))
      val gcd13 = MP.gcdFiniteField f13Ff (p13A, p13B)
      val () = check ("gcdFiniteField over F_13 (EEZ)", MP.equal f13R (gcd13, g13))
      val (lc13, facs13) = MP.factorFiniteField f13Ff p13A
      val prod13 = List.foldl (fn ((g, e), acc) => MP.mul f13R (acc, MP.pow f13R (g, e)))
                     (MP.const f13R (sp2, lc13)) facs13
      val () = check ("factorFiniteField F_13 exact product", MP.equal f13R (prod13, p13A))
      val () = check ("factorFiniteField F_13 finds >= 2 factors", List.length facs13 >= 2)

      (* Multivariate factorization over F_2 including char-2 square (x + y)^2 = x^2 + y^2 and small-field lift *)
      val f2Ff = RC.gf2FiniteFieldCtx
      val f2R = #ring (#field f2Ff)
      val xF2 = MP.var f2R (sp2, 0)
      val yF2 = MP.var f2R (sp2, 1)
      val sqF2 = MP.add f2R (MP.pow f2R (xF2, 2), MP.pow f2R (yF2, 2)) (* (x+y)^2 in F_2 *)
      val (lc2a, facs2a) = MP.factorFiniteField f2Ff sqF2
      val () = check ("factorFiniteField F_2 inseparable square x^2+y^2 = (x+y)^2",
        lc2a andalso List.length facs2a = 1 andalso #2 (hd facs2a) = 2)
      val prodF2Poly = MP.mul f2R (MP.add f2R (MP.add f2R (xF2, yF2), MP.const f2R (sp2, true)),
                                   MP.add f2R (MP.pow f2R (xF2, 2), MP.add f2R (yF2, MP.const f2R (sp2, true))))
      val (lc2b, facs2b) = MP.factorFiniteField f2Ff prodF2Poly
      val recF2 = List.foldl (fn ((g, e), acc) => MP.mul f2R (acc, MP.pow f2R (g, e)))
                    (MP.const f2R (sp2, lc2b)) facs2b
      val () = check ("factorFiniteField F_2 product splits into 2 factors",
        List.length facs2b = 2 andalso MP.equal f2R (recF2, prodF2Poly))

      (* Multivariate factorization over F_9 *)
      val f9 = FF.init (z 3, 2)
      val f9Ff = FF.finiteFieldCtx f9
      val f9R = #ring (#field f9Ff)
      val x9 = MP.var f9R (sp2, 0)
      val y9 = MP.var f9R (sp2, 1)
      val f9Poly = MP.add f9R (MP.pow f9R (x9, 2), MP.pow f9R (y9, 2)) (* x^2 + y^2 splits over F_9 since -1 is a square! *)
      val (lc9, facs9) = MP.factorFiniteField f9Ff f9Poly
      val rec9 = List.foldl (fn ((g, e), acc) => MP.mul f9R (acc, MP.pow f9R (g, e)))
                   (MP.const f9R (sp2, lc9)) facs9
      val () = check ("factorFiniteField F_9 splits x^2 + y^2 into 2 linear factors",
        List.length facs9 = 2 andalso MP.equal f9R (rec9, f9Poly))

      (* Multivariate factorization over Q(sqrt(2)): x^2 - 2*y^2 = (x - a*y)(x + a*y) *)
      val minSqrt2 = rp [~2, 0, 1]
      val extF = PC.algExtFieldCtx qF (RP.toCoeffs minSqrt2, "a")
      val extR = #ring extF
      val xE = MP.var extR (sp2, 0)
      val yE = MP.var extR (sp2, 1)
      val fExt = MP.sub extR (MP.pow extR (xE, 2),
                              MP.scale extR (Vector.fromList [qi 2], MP.pow extR (yE, 2)))
      val (lcE, facsE) = MP.factorAlgExtQ minSqrt2 fExt
      val recE = List.foldl (fn ((g, e), acc) => MP.mul extR (acc, MP.pow extR (g, e)))
                   (MP.const extR (sp2, lcE)) facsE
      val () = check ("factorAlgExtQ splits x^2 - 2y^2 over Q(sqrt(2))",
        List.length facsE = 2 andalso MP.equal extR (recE, fExt))

      (* MPoly.ringCtx & integralDomainCtx *)
      val mRCtx = MP.ringCtx (qR, sp2)
      val () = check ("MPoly.ringCtx basic arithmetic",
        #equal mRCtx (#mul mRCtx (MP.add qR (x2, y2), MP.sub qR (x2, y2)),
                      MP.sub qR (MP.pow qR (x2, 2), MP.pow qR (y2, 2))))
      val mDCtx = MP.integralDomainCtx (qF, sp2)
      val () = check ("MPoly.integralDomainCtx exactDiv",
        Option.isSome (#exactDiv mDCtx (MP.sub qR (MP.pow qR (x2, 2), MP.pow qR (y2, 2)),
                                        MP.add qR (x2, y2))))
      val () = expectMathError ("factorRat zero raises Domain", MathError.Domain,
        fn () => MP.factorRat (MP.zero sp2))
    in
      ()
    end

  val tests =
    Test.describe "math/poly/p4_poly_ext"
      [Test.it "poly-ctx-and-factor-extensions" testPolyCtxAndFactorExtensions,
       Test.it "mpoly-gcd-resultant-and-factoring" testMPolyGcdResultantAndFactoring]
end

structure P4PolyExtTestMain =
  Main (struct val name = "math/poly/p4_poly_ext" val tests = P4PolyExtTest.tests end)
val () = P4PolyExtTestMain.main ()
