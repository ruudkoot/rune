(* libraries: test/unit test/property rational math/algebra math/nt math/realinf math/poly *)
(* QuickCheck property laws for lib/math/poly:
   1. PolyCtx Euclidean division and Bezout gcdExt over Q and F_q.
   2. IntPoly and RatPoly deriv / subst product and chain rules.
   3. PolyFactor.factorIntPoly and PolyCtx.factorModPrime reconstruction and irreducibility.
   4. PowerSeries mul(s, inv s) = 1 and exp(log(1 + x*s)) = 1 + x*s.
   5. MPoly distributive / commutative ring axioms and eval homomorphism. *)
structure PolyPropsTests =
struct
  structure R = Rational
  structure IP = IntPoly
  structure RP = RatPoly
  structure PC = PolyCtx
  structure PS = PowerSeries
  structure MP = MPoly

  fun z (n : int) : IntInf.int = IntInf.fromInt n

  fun runProp (name : string, cases : int, prop : Prop.prop) : unit =
    let
      val cfg : Check.config = {
        seed = #seed Check.default,
        tests = cases,
        maxSize = 100,
        maxDiscards = cases * 5,
        maxShrinks = 2000,
        exhaustiveBelow = 0,
        smallScope = 32
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then ()
      else Expect.fail (Check.report name res)
    end

  fun polyEq (rctx : 'a RingCtx.ring_ctx) (a : 'a PC.poly, b : 'a PC.poly) : bool =
    PC.degree (PC.sub rctx (a, b)) = ~1

  (* Law 1: PolyCtx Euclidean division and Bezout gcdExt over Q and F_q *)
  fun lawPolyCtxEuclideanAndBezout () =
    let
      val qf = RingCtx.ratFieldCtx
      val qr = #ring qf
      val ffParams = Vector.fromList [(2, 2), (3, 2), (5, 1), (7, 1)]
      val genInts = Gen.listOf (Gen.intRange (0, 5)) (Gen.intRange (~6, 6))
      val gen = Gen.pair (Gen.elements ffParams, Gen.pair (genInts, genInts))
      fun show ((p, d), (cs1, cs2)) =
        "F_(" ^ Int.toString p ^ "^" ^ Int.toString d ^ ") deg1=" ^
        Int.toString (List.length cs1 - 1) ^ " deg2=" ^ Int.toString (List.length cs2 - 1)
    in
      runProp ("poly-ctx-euclidean-bezout", 80,
        Prop.forAllGen (gen, show) (fn ((p, d), (cs1, cs2)) =>
          let
            val paQ = PC.normalize qr (Vector.fromList (List.map (fn n => R.make (z n, z 3)) cs1))
            val pbRawQ = PC.normalize qr (Vector.fromList (List.map (fn n => R.make (z n, z 2)) cs2))
            val pbQ = if PC.degree pbRawQ < 0 then Vector.fromList [R.one] else pbRawQ
            val (qQ, rQ) = PC.divRem qf (paQ, pbQ)
            val divOkQ =
              PC.degree rQ < PC.degree pbQ andalso
              polyEq qr (paQ, PC.add qr (PC.mul qr (qQ, pbQ), rQ))
            val {g = gQ, u = uQ, v = vQ} = PC.gcdExt qf (paQ, pbQ)
            val bezOkQ =
              polyEq qr (gQ, PC.gcd qf (paQ, pbQ)) andalso
              polyEq qr (PC.add qr (PC.mul qr (uQ, paQ), PC.mul qr (vQ, pbQ)), gQ)

            val ff = FiniteField.init (z p, d)
            val fctx = FiniteField.fieldCtx ff
            val rctx = #ring fctx
            fun mkFfPoly cs =
              PC.normalize rctx (Vector.fromList (List.map (fn n => FiniteField.ofInt (ff, z n)) cs))
            val paF = mkFfPoly cs1
            val pbRawF = mkFfPoly cs2
            val pbF = if PC.degree pbRawF < 0 then Vector.fromList [FiniteField.one ff] else pbRawF
            val (qF, rF) = PC.divRem fctx (paF, pbF)
            val divOkF =
              PC.degree rF < PC.degree pbF andalso
              polyEq rctx (paF, PC.add rctx (PC.mul rctx (qF, pbF), rF))
            val {g = gF, u = uF, v = vF} = PC.gcdExt fctx (paF, pbF)
            val bezOkF =
              polyEq rctx (gF, PC.gcd fctx (paF, pbF)) andalso
              polyEq rctx (PC.add rctx (PC.mul rctx (uF, paF), PC.mul rctx (vF, pbF)), gF)
          in
            Prop.holds (divOkQ andalso bezOkQ andalso divOkF andalso bezOkF)
          end))
    end

  (* Law 2: IntPoly and RatPoly deriv / subst product and chain rules *)
  fun lawPolyDerivAndSubstRules () =
    let
      val genInts = Gen.listOf (Gen.intRange (0, 4)) (Gen.intRange (~8, 8))
      val gen = Gen.pair (genInts, genInts)
      fun show (cs1, cs2) =
        "len1=" ^ Int.toString (List.length cs1) ^ " len2=" ^ Int.toString (List.length cs2)
    in
      runProp ("poly-deriv-subst-rules", 100,
        Prop.forAllGen (gen, show) (fn (cs1, cs2) =>
          let
            val fI = IP.fromCoeffs (Vector.fromList (List.map z cs1))
            val gI = IP.fromCoeffs (Vector.fromList (List.map z cs2))
            val prodRuleI =
              IP.deriv (IP.mul (fI, gI)) =
              IP.add (IP.mul (IP.deriv fI, gI), IP.mul (fI, IP.deriv gI))
            val chainRuleI =
              IP.deriv (IP.subst (fI, gI)) =
              IP.mul (IP.subst (IP.deriv fI, gI), IP.deriv gI)

            val fR = RP.fromCoeffs (Vector.fromList (List.map (fn n => R.make (z n, z 3)) cs1))
            val gR = RP.fromCoeffs (Vector.fromList (List.map (fn n => R.make (z n, z 5)) cs2))
            val prodRuleR =
              RP.deriv (RP.mul (fR, gR)) =
              RP.add (RP.mul (RP.deriv fR, gR), RP.mul (fR, RP.deriv gR))
            val chainRuleR =
              RP.deriv (RP.subst (fR, gR)) =
              RP.mul (RP.subst (RP.deriv fR, gR), RP.deriv gR)
          in
            Prop.holds (prodRuleI andalso chainRuleI andalso prodRuleR andalso chainRuleR)
          end))
    end

  (* Law 3: PolyFactor.factorIntPoly and PolyCtx.factorModPrime reconstruction *)
  fun lawPolyFactorReconstruction () =
    let
      val primes = Vector.fromList [2, 3, 5, 7, 11]
      val genFactor = Gen.listOf (Gen.intRange (1, 3)) (Gen.intRange (~4, 4))
      val gen = Gen.triple (Gen.elements primes, Gen.intRange (~5, 5), Gen.triple (genFactor, genFactor, Gen.intRange (1, 2)))
      fun show (p, c, (f1, f2, e1)) =
        "p=" ^ Int.toString p ^ " c=" ^ Int.toString c ^
        " deg1=" ^ Int.toString (List.length f1) ^ " deg2=" ^ Int.toString (List.length f2) ^
        " e1=" ^ Int.toString e1
      fun modPoly (p : IntInf.int, f : IP.t) : IP.t =
        IP.fromCoeffs (Vector.map (fn k => IntInf.mod (k, p)) (IP.toCoeffs f))
    in
      runProp ("poly-factor-reconstruct", 40,
        Prop.forAllGen (gen, show) (fn (pi, ci, (cs1, cs2, e1)) =>
          let
            val p = z pi
            val c = if ci = 0 then z 1 else z ci
            val a = IP.fromCoeffs (Vector.fromList (List.map z cs1 @ [z 1]))
            val b = IP.fromCoeffs (Vector.fromList (List.map z cs2 @ [z 1]))
            val poly = IP.scale (c, IP.mul (IP.pow (a, e1), b))
            val (content, facsZ) = PolyFactor.factorIntPoly poly
            val reconZ =
              List.foldl (fn ((fi, ei), acc) => IP.mul (acc, IP.pow (fi, ei)))
                (IP.const content) facsZ
            val zOk =
              reconZ = poly andalso
              List.all (fn (fi, ei) => ei >= 1 andalso PolyFactor.isIrreducibleInt fi) facsZ

            val polyMod = modPoly (p, poly)
            val fpOk =
              if IP.isZero polyMod then true
              else
                let
                  val (lc, facsFp) = PC.factorModPrime (p, polyMod)
                  val reconFp =
                    List.foldl (fn ((fi, ei), acc) => IP.mul (acc, IP.pow (fi, ei)))
                      (IP.const lc) facsFp
                  val ff = FiniteField.init (p, 1)
                  val fctx = FiniteField.finiteFieldCtx ff
                  val rctx = #ring (#field fctx)
                  fun toFfPoly f =
                    PC.normalize rctx (Vector.map (fn k => FiniteField.ofInt (ff, k)) (IP.toCoeffs f))
                in
                  modPoly (p, reconFp) = polyMod andalso
                  List.all (fn (fi, ei) =>
                    ei >= 1 andalso PC.isIrreducibleFiniteField fctx (toFfPoly fi)) facsFp
                end
          in
            Prop.holds (zOk andalso fpOk)
          end))
    end

  (* Law 4: PowerSeries mul(s, inv s) = 1 and exp(log(1 + x*s)) = 1 + x*s *)
  fun lawPowerSeriesInvAndExpLog () =
    let
      val gen = Gen.pair (
        Gen.intRange (~10, 10),
        Gen.listOf (Gen.return 6) (Gen.intRange (~6, 6))
      )
      fun show (c0, tail) =
        "c0=" ^ Int.toString c0 ^ " len=" ^ Int.toString (List.length tail)
    in
      runProp ("poly-powerseries-inv-explog", 80,
        Prop.forAllGen (gen, show) (fn (c0i, tail) =>
          let
            val qf = RingCtx.ratFieldCtx
            val qr = #ring qf
            val c0 = R.make (z (if c0i = 0 then 1 else c0i), z 2)
            val tailR = List.map (fn n => R.make (z n, z 3)) tail
            val s = PS.fromCoeffs qr {valuation = 0, coeffs = Vector.fromList (c0 :: tailR)}
            val invS = PS.inv qf s
            val prod = PS.mul qr (s, invS)
            val pPrec = PS.relPrec prod
            val invOk =
              PS.valuation prod = 0 andalso pPrec >= 6 andalso
              PS.coeff qr (prod, 0) = R.one andalso
              List.all (fn k => PS.coeff qr (prod, k) = R.zero)
                (List.tabulate (pPrec - 1, fn k => k + 1))

            val onePlusXs = PS.fromCoeffs qr {valuation = 0, coeffs = Vector.fromList (R.one :: tailR)}
            val rt = PS.exp qf (PS.log qf onePlusXs)
            val nCmp = Int.min (PS.relPrec onePlusXs, PS.relPrec rt)
            val expLogOk =
              PS.valuation rt = 0 andalso nCmp >= 6 andalso
              List.all (fn k => PS.coeff qr (rt, k) = PS.coeff qr (onePlusXs, k))
                (List.tabulate (nCmp, fn k => k))
          in
            Prop.holds (invOk andalso expLogOk)
          end))
    end

  (* Law 5: MPoly ring axioms and eval homomorphism *)
  fun lawMPolyRingAndEval () =
    let
      val spec : MP.ring_spec = {vars = Vector.fromList ["x", "y", "z"]}
      val genTerm = Gen.pair (
        Gen.intRange (~10, 10),
        Gen.triple (Gen.intRange (0, 3), Gen.intRange (0, 3), Gen.intRange (0, 3))
      )
      val genPoly = Gen.listOf (Gen.intRange (0, 4)) genTerm
      val genPt = Gen.triple (Gen.intRange (~5, 5), Gen.intRange (~5, 5), Gen.intRange (~5, 5))
      val gen = Gen.pair (Gen.triple (genPoly, genPoly, genPoly), genPt)
      fun show ((t1, t2, t3), (x, y, zv)) =
        "terms=(" ^ Int.toString (List.length t1) ^ "," ^
        Int.toString (List.length t2) ^ "," ^ Int.toString (List.length t3) ^
        ") pt=(" ^ Int.toString x ^ "," ^ Int.toString y ^ "," ^ Int.toString zv ^ ")"
      fun mkP terms =
        MP.fromTerms RingCtx.intRingCtx (spec,
          List.map (fn (c, (e0, e1, e2)) => (z c, Vector.fromList [e0, e1, e2])) terms)
      fun mpEq (a, b) = List.null (MP.toTerms (MP.sub RingCtx.intRingCtx (a, b)))
    in
      runProp ("poly-mpoly-ring-eval", 80,
        Prop.forAllGen (gen, show) (fn ((t1, t2, t3), (xv, yv, zv)) =>
          let
            val rctx = RingCtx.intRingCtx
            val a = mkP t1
            val b = mkP t2
            val c = mkP t3
            val pt = Vector.fromList [z xv, z yv, z zv]
            val addComm = mpEq (MP.add rctx (a, b), MP.add rctx (b, a))
            val addAssoc = mpEq (MP.add rctx (MP.add rctx (a, b), c), MP.add rctx (a, MP.add rctx (b, c)))
            val mulComm = mpEq (MP.mul rctx (a, b), MP.mul rctx (b, a))
            val mulAssoc = mpEq (MP.mul rctx (MP.mul rctx (a, b), c), MP.mul rctx (a, MP.mul rctx (b, c)))
            val distrib = mpEq (MP.mul rctx (a, MP.add rctx (b, c)),
                                MP.add rctx (MP.mul rctx (a, b), MP.mul rctx (a, c)))
            val ea = MP.eval rctx (a, pt)
            val eb = MP.eval rctx (b, pt)
            val evalAdd = MP.eval rctx (MP.add rctx (a, b), pt) = IntInf.+ (ea, eb)
            val evalMul = MP.eval rctx (MP.mul rctx (a, b), pt) = IntInf.* (ea, eb)
          in
            Prop.holds (addComm andalso addAssoc andalso mulComm andalso
                        mulAssoc andalso distrib andalso evalAdd andalso evalMul)
          end))
    end

  val tests =
    Test.describe "math/poly/props"
      [Test.it "law-polyctx-euclidean-bezout" lawPolyCtxEuclideanAndBezout,
       Test.it "law-poly-deriv-subst-rules" lawPolyDerivAndSubstRules,
       Test.it "law-polyfactor-reconstruct" lawPolyFactorReconstruction,
       Test.it "law-powerseries-inv-explog" lawPowerSeriesInvAndExpLog,
       Test.it "law-mpoly-ring-eval" lawMPolyRingAndEval]
end

structure PolyPropsTestsMain =
  Main (struct val name = "math/poly/props" val tests = PolyPropsTests.tests end)
val () = PolyPropsTestsMain.main ()
