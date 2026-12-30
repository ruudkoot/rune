(* libraries: test/unit rational math/algebra math/nt math/realinf math/poly *)
(* M11 black-box acceptance tests for lib/math/poly:
   RatFunc and PowerSeries. *)

structure RatFuncSeriesTest =
struct
  structure R = Rational
  structure RF = RatFunc
  structure PS = PowerSeries
  structure PC = PolyCtx
  structure RC = RingCtx

  fun z (n : int) : IntInf.int = IntInf.fromInt n

  fun q (n : int, d : int) : R.t = R.make (z n, z d)

  fun qi (n : int) : R.t = R.make (z n, z 1)

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    Expect.raises
      (label,
       fn MathError.Error {kind, ...} => kind = expected | _ => false,
       f)

  (* ---- Field Context Constructors (Q, F_2, F_5, F_7, F_9) ---- *)

  val qCtx : R.t RC.field_ctx = RC.ratFieldCtx

  fun modPos (a : int, p : int) : int =
    let val r = a mod p in if r < 0 then r + p else r end

  fun extGcdInt (a : int, b : int) : int * int * int =
    if b = 0 then (a, 1, 0)
    else
      let
        val (g, x, y) = extGcdInt (b, a mod b)
      in
        (g, y, x - (a div b) * y)
      end

  fun mkPrimeField (p : int) : int RC.field_ctx =
    let
      fun norm x = modPos (x, p)
      fun invFn x =
        let
          val a = norm x
        in
          if a = 0 then
            raise MathError.Error {kind = MathError.DivByZero, oper = "fpInv", msg = "zero"}
          else
            let val (_, s, _) = extGcdInt (a, p) in norm s end
        end
      fun invOptFn x =
        if norm x = 0 then NONE else SOME (invFn x)
      fun fromIntFn (k : IntInf.int) : int =
        let
          val r = IntInf.mod (k, z p)
          val n = IntInf.toInt (if IntInf.< (r, z 0) then IntInf.+ (r, z p) else r)
        in
          n
        end
      val ring : int RC.ring_ctx =
        { zero = 0,
          one = 1,
          add = fn (a, b) => norm (a + b),
          sub = fn (a, b) => norm (a - b),
          neg = fn a => norm (~a),
          mul = fn (a, b) => norm (a * b),
          equal = fn (a, b) => norm a = norm b,
          compare = fn (a, b) => Int.compare (norm a, norm b),
          isZero = fn a => norm a = 0,
          fromInt = fromIntFn,
          invOpt = invOptFn,
          characteristic = z p,
          isCommutative = true,
          name = "F_" ^ Int.toString p,
          toString = Int.toString }
    in
      { ring = ring,
        inv = invFn,
        divF = fn (a, b) => norm (a * invFn b),
        fromRational = fn r =>
          let
            val num = fromIntFn (R.num r)
            val den = fromIntFn (R.den r)
          in
            norm (num * invFn den)
          end }
    end

  val f2Ctx : int RC.field_ctx = mkPrimeField 2
  val f5Ctx : int RC.field_ctx = mkPrimeField 5
  val f7Ctx : int RC.field_ctx = mkPrimeField 7

  (* F_9 = F_3[i] / (i^2 + 1), elements (a, b) representing a + b*i *)
  val f9Ctx : (int * int) RC.field_ctx =
    let
      fun m3 x = modPos (x, 3)
      fun norm (a, b) = (m3 a, m3 b)
      fun addF ((a1, b1), (a2, b2)) = (m3 (a1 + a2), m3 (b1 + b2))
      fun subF ((a1, b1), (a2, b2)) = (m3 (a1 - a2), m3 (b1 - b2))
      fun negF (a, b) = (m3 (~a), m3 (~b))
      fun mulF ((a1, b1), (a2, b2)) =
        (m3 (a1 * a2 - b1 * b2), m3 (a1 * b2 + b1 * a2))
      fun isZeroF (a, b) = m3 a = 0 andalso m3 b = 0
      fun eqF ((a1, b1), (a2, b2)) = m3 a1 = m3 a2 andalso m3 b1 = m3 b2
      fun cmpF ((a1, b1), (a2, b2)) =
        case Int.compare (m3 a1, m3 a2) of
          EQUAL => Int.compare (m3 b1, m3 b2)
        | ord => ord
      fun invF (a, b) =
        let
          val x = m3 a
          val y = m3 b
          val nrm = m3 (x * x + y * y)
        in
          if nrm = 0 then
            raise MathError.Error {kind = MathError.DivByZero, oper = "f9Inv", msg = "zero"}
          else
            (* nrm in {1, 2} mod 3, so inv(nrm) = nrm *)
            (m3 (x * nrm), m3 ((~y) * nrm))
        end
      fun invOptF p = if isZeroF p then NONE else SOME (invF p)
      fun fromIntF (k : IntInf.int) =
        let
          val r = IntInf.mod (k, z 3)
          val n = IntInf.toInt (if IntInf.< (r, z 0) then IntInf.+ (r, z 3) else r)
        in
          (n, 0)
        end
      fun toStr (a, b) = Int.toString (m3 a) ^ "+" ^ Int.toString (m3 b) ^ "i"
      val ring : (int * int) RC.ring_ctx =
        { zero = (0, 0),
          one = (1, 0),
          add = addF,
          sub = subF,
          neg = negF,
          mul = mulF,
          equal = eqF,
          compare = cmpF,
          isZero = isZeroF,
          fromInt = fromIntF,
          invOpt = invOptF,
          characteristic = z 3,
          isCommutative = true,
          name = "F_9",
          toString = toStr }
    in
      { ring = ring,
        inv = invF,
        divF = fn (u, v) => mulF (u, invF v),
        fromRational = fn r =>
          let
            val n = fromIntF (R.num r)
            val d = fromIntF (R.den r)
          in
            mulF (n, invF d)
          end }
    end

  (* ---- Generic Field and PolyCtx Helpers ---- *)

  fun powField (ctx : 'a RC.field_ctx) (a : 'a, e : int) : 'a =
    let
      val r = #ring ctx
      fun go (b, k, acc) =
        if k = 0 then acc
        else if k mod 2 = 1 then go (#mul r (b, b), k div 2, #mul r (acc, b))
        else go (#mul r (b, b), k div 2, acc)
    in
      if e >= 0 then go (a, e, #one r)
      else go (#inv ctx a, ~e, #one r)
    end

  fun polyFromList (r : 'a RC.ring_ctx) (cs : 'a list) : 'a PC.poly =
    PC.normalize r (Vector.fromList cs)

  fun polyOne (r : 'a RC.ring_ctx) : 'a PC.poly =
    Vector.fromList [#one r]

  fun polyZero () : 'a PC.poly = Vector.fromList []

  fun polyX (r : 'a RC.ring_ctx) : 'a PC.poly =
    Vector.fromList [#zero r, #one r]

  fun polyLead (r : 'a RC.ring_ctx) (p : 'a PC.poly) : 'a =
    let val n = Vector.length p
    in if n = 0 then #zero r else Vector.sub (p, n - 1) end

  fun polyEq (r : 'a RC.ring_ctx) (p : 'a PC.poly, q : 'a PC.poly) : bool =
    let
      val np = PC.normalize r p
      val nq = PC.normalize r q
      val len = Vector.length np
    in
      len = Vector.length nq andalso
      List.all (fn i => #equal r (Vector.sub (np, i), Vector.sub (nq, i)))
        (List.tabulate (len, fn i => i))
    end

  fun rfEq (ctx : 'a RC.field_ctx) (a : 'a RF.rfrac, b : 'a RF.rfrac) : bool =
    let val r = #ring ctx
    in
      polyEq r (RF.numerator a, RF.numerator b) andalso
      polyEq r (RF.denominator a, RF.denominator b)
    end

  fun rfIsCanonical (ctx : 'a RC.field_ctx) (f : 'a RF.rfrac) : bool =
    let
      val r = #ring ctx
      val num = RF.numerator f
      val den = RF.denominator f
      val g = PC.gcd ctx (num, den)
    in
      Vector.length den >= 1 andalso
      #equal r (polyLead r den, #one r) andalso
      PC.degree g = 0 andalso
      (not (#isZero r (polyLead r num)) orelse
       (Vector.length num = 0 andalso polyEq r (den, polyOne r)))
    end

  fun serToCoeffs (r : 'a RC.ring_ctx) (s : 'a PS.ser) : 'a list =
    let
      val v = PS.valuation s
      val p = PS.relPrec s
    in
      List.tabulate (p, fn i => PS.coeff r (s, v + i))
    end

  fun serEq (r : 'a RC.ring_ctx) (a : 'a PS.ser, b : 'a PS.ser) : bool =
    let
      val va = PS.valuation a
      val vb = PS.valuation b
      val pa = PS.relPrec a
      val pb = PS.relPrec b
    in
      va = vb andalso pa = pb andalso
      List.all (fn i => #equal r (PS.coeff r (a, va + i), PS.coeff r (b, vb + i)))
        (List.tabulate (pa, fn i => i))
    end

  fun serIsExactZeroTo (s : 'a PS.ser, absPrec : int) : bool =
    PS.relPrec s = 0 andalso PS.valuation s = absPrec

  (* ---- 1. RatFunc Acceptance Tests ---- *)

  fun testRatFuncCanonicalAndArith () =
    let
      (* Generic property suite over any field ctx *)
      fun runFieldSuite (label : string, ctx : 'a RC.field_ctx,
                         c1 : 'a, c2 : 'a, c3 : 'a, c4 : 'a) : unit =
        let
          val r = #ring ctx
          val rfCtx = RF.fieldCtx ctx
          val rfR = #ring rfCtx
          val rfZero = #zero rfR
          val rfOne = #one rfR

          fun pList cs = polyFromList r cs
          val oneP = polyOne r
          val xP = polyX r

          (* (c1*x + c2) * (x - c3) / ((c4*x + c1) * (x - c3)) *)
          val common = pList [#neg r c3, #one r]
          val pNumRaw = PC.mul r (pList [c2, c1], common)
          val pDenRaw = PC.mul r (pList [c1, c4], common)
          val f = RF.make ctx (pNumRaw, pDenRaw)

          val g = RF.make ctx (pList [c1, c2], pList [c3, c4])
          val h = RF.make ctx (pList [c4, c1, c2], pList [c2, #one r])

          val f0 = RF.make ctx (polyZero (), pList [c1, c4])
          val fFromPoly = RF.make ctx (pList [c2, c1], oneP)
          val fAdd = RF.add ctx (f, g)
          val fSub = RF.sub ctx (f, g)
          val fNeg = RF.neg ctx f
          val fMul = RF.mul ctx (f, g)
          val fInv = RF.inv ctx f
          val fDiv = RF.divF ctx (f, g)
        in
          Expect.that (label ^ "-zero-canonical",
            rfEq ctx (f0, rfZero) andalso rfIsCanonical ctx f0 andalso
            Vector.length (RF.numerator f0) = 0 andalso
            polyEq r (RF.denominator f0, oneP));
          Expect.that (label ^ "-one-canonical",
            rfIsCanonical ctx rfOne andalso
            polyEq r (RF.numerator rfOne, oneP) andalso
            polyEq r (RF.denominator rfOne, oneP));
          Expect.that (label ^ "-fromPoly-canonical",
            rfIsCanonical ctx fFromPoly andalso
            polyEq r (RF.numerator fFromPoly, pList [c2, c1]) andalso
            polyEq r (RF.denominator fFromPoly, oneP));
          Expect.that (label ^ "-gcd-monic-reduced",
            rfIsCanonical ctx f andalso PC.degree (RF.denominator f) = 1);
          Expect.that (label ^ "-all-ops-canonical",
            List.all (rfIsCanonical ctx) [fAdd, fSub, fNeg, fMul, fInv, fDiv]);

          (* Field axioms *)
          Expect.that (label ^ "-add-comm",
            rfEq ctx (RF.add ctx (f, g), RF.add ctx (g, f)));
          Expect.that (label ^ "-add-neg-zero",
            rfEq ctx (RF.add ctx (f, fNeg), rfZero) andalso
            rfEq ctx (RF.sub ctx (f, f), rfZero));
          Expect.that (label ^ "-mul-assoc",
            rfEq ctx (RF.mul ctx (RF.mul ctx (f, g), h),
                      RF.mul ctx (f, RF.mul ctx (g, h))));
          Expect.that (label ^ "-distrib",
            rfEq ctx (RF.mul ctx (f, RF.add ctx (g, h)),
                      RF.add ctx (RF.mul ctx (f, g), RF.mul ctx (f, h))));
          Expect.that (label ^ "-inv",
            rfEq ctx (RF.mul ctx (f, fInv), rfOne));
          Expect.that (label ^ "-divF",
            rfEq ctx (fDiv, RF.mul ctx (f, RF.inv ctx g)));

          (* Powers: positive, zero, negative *)
          Expect.that (label ^ "-pow-pos",
            rfEq ctx (powField rfCtx (f, 3),
                      RF.mul ctx (f, RF.mul ctx (f, f))));
          Expect.that (label ^ "-pow-0",
            rfEq ctx (powField rfCtx (f, 0), rfOne) andalso
            rfEq ctx (powField rfCtx (rfZero, 0), rfOne));
          Expect.that (label ^ "-pow-neg",
            rfEq ctx (powField rfCtx (f, ~2),
                      RF.inv ctx (RF.mul ctx (f, f))) andalso
            rfEq ctx (RF.mul ctx (powField rfCtx (f, 2), powField rfCtx (f, ~2)),
                      rfOne));

          (* Product rule for deriv *)
          Expect.that (label ^ "-deriv-product-rule",
            rfEq ctx (RF.deriv ctx (RF.mul ctx (f, g)),
                      RF.add ctx (RF.mul ctx (RF.deriv ctx f, g),
                                  RF.mul ctx (f, RF.deriv ctx g))));
          (* Quotient rule: (f/g)' = (f'g - fg')/g^2 *)
          Expect.that (label ^ "-deriv-quotient-rule",
            rfEq ctx (RF.deriv ctx (RF.divF ctx (f, g)),
                      RF.divF ctx (RF.sub ctx (RF.mul ctx (RF.deriv ctx f, g),
                                               RF.mul ctx (f, RF.deriv ctx g)),
                                   RF.mul ctx (g, g))));

          (* DivByZero errors *)
          expectMathError (label ^ "-make-zero-den", MathError.DivByZero,
            fn () => RF.make ctx (xP, polyZero ()));
          expectMathError (label ^ "-inv-zero", MathError.DivByZero,
            fn () => RF.inv ctx rfZero);
          expectMathError (label ^ "-div-zero", MathError.DivByZero,
            fn () => RF.divF ctx (f, rfZero));
          expectMathError (label ^ "-pow-neg-zero", MathError.DivByZero,
            fn () => powField rfCtx (rfZero, ~1))
        end

      (* Q exact reduction & evaluation *)
      val qR = #ring qCtx
      val fQ = RF.make qCtx (polyFromList qR [qi ~2, qi 0, qi 2, qi 0],
                             polyFromList qR [qi ~6, qi 6, qi 0])
      (* (2x^2 - 2) / (6x - 6) = (x + 1)/3 = (1/3 x + 1/3) / 1 *)
      val fQExp = RF.make qCtx (polyFromList qR [q (1, 3), q (1, 3)], polyOne qR)
      val fQPole = RF.make qCtx (polyFromList qR [qi 1, qi 1], polyFromList qR [qi ~2, qi 1])

      (* F_5: char-5 derivative of x^5 and x^5/(x+1) *)
      val f5R = #ring f5Ctx
      val x5F5 = RF.make f5Ctx (polyFromList f5R [0, 0, 0, 0, 0, 1], polyOne f5R)
      val x5OverXp1 = RF.make f5Ctx (polyFromList f5R [0, 0, 0, 0, 0, 1], polyFromList f5R [1, 1])
      val x5OverXp1DerivExp =
        RF.make f5Ctx (polyFromList f5R [0, 0, 0, 0, 0, 4], polyFromList f5R [1, 2, 1])

      (* F_9 (char 3): derivative of x^3 and x^3/(x - i) *)
      val f9R = #ring f9Ctx
      val i9 = (0, 1)
      val x3F9 = RF.make f9Ctx
        (polyFromList f9R [(0, 0), (0, 0), (0, 0), (1, 0)], polyOne f9R)
      val x3OverXmi = RF.make f9Ctx
        (polyFromList f9R [(0, 0), (0, 0), (0, 0), (1, 0)],
         polyFromList f9R [(0, 2), (1, 0)])
      val x3OverXmiDerivExp = RF.make f9Ctx
        (polyFromList f9R [(0, 0), (0, 0), (0, 0), (2, 0)],
         polyFromList f9R [(2, 0), (0, 1), (1, 0)])
    in
      runFieldSuite ("rf-Q", qCtx, q (2, 3), q (~5, 7), q (1, 2), q (3, 4));
      runFieldSuite ("rf-F5", f5Ctx, 2, 3, 4, 1);
      runFieldSuite ("rf-F9", f9Ctx, (1, 1), (2, 1), (0, 2), (2, 0));

      Expect.that ("rf-Q-exact-reduce", rfEq qCtx (fQ, fQExp));
      Expect.eq R.toString ("rf-Q-eval-removable-sing", q (2, 3),
        fn () => RF.eval qCtx (fQ, qi 1));
      Expect.eq R.toString ("rf-Q-eval-regular", q (4, 1),
        fn () => RF.eval qCtx (fQPole, qi 3));
      expectMathError ("rf-Q-eval-pole", MathError.DivByZero,
        fn () => RF.eval qCtx (fQPole, qi 2));

      Expect.that ("rf-F5-deriv-x5-zero",
        rfEq f5Ctx (RF.deriv f5Ctx x5F5, #zero (#ring (RF.fieldCtx f5Ctx))));
      Expect.that ("rf-F5-deriv-x5-over-xp1",
        rfEq f5Ctx (RF.deriv f5Ctx x5OverXp1, x5OverXp1DerivExp));
      expectMathError ("rf-F5-eval-pole", MathError.DivByZero,
        fn () => RF.eval f5Ctx (x5OverXp1, 4));

      Expect.that ("rf-F9-deriv-x3-zero",
        rfEq f9Ctx (RF.deriv f9Ctx x3F9, #zero (#ring (RF.fieldCtx f9Ctx))));
      Expect.that ("rf-F9-deriv-x3-over-xmi",
        rfEq f9Ctx (RF.deriv f9Ctx x3OverXmi, x3OverXmiDerivExp));
      expectMathError ("rf-F9-eval-pole", MathError.DivByZero,
        fn () => RF.eval f9Ctx (x3OverXmi, i9))
    end

  fun testRatFuncFixesAndFieldCtx () =
    let
      (* Clean exact checks for F_5 and F_9 eval + PolyCtx over RatFunc.fieldCtx *)
      val f5R = #ring f5Ctx
      val x5OverXp1 = RF.make f5Ctx (polyFromList f5R [0, 0, 0, 0, 0, 1], polyFromList f5R [1, 1])

      val f9R = #ring f9Ctx
      val i9 = (0, 1)
      val x3OverXmi = RF.make f9Ctx
        (polyFromList f9R [(0, 0), (0, 0), (0, 0), (1, 0)],
         polyFromList f9R [(0, 2), (1, 0)])

      (* PolyCtx over RatFunc.fieldCtx qCtx: Q(x)[T] *)
      val rfCtx = RF.fieldCtx qCtx
      val rfR = #ring rfCtx
      val qR = #ring qCtx
      val rfZero = #zero rfR
      val rfOne = #one rfR

      val rInvX = RF.make qCtx (polyOne qR, polyX qR) (* 1 / x *)
      val rXOverXp1 = RF.make qCtx (polyX qR, polyFromList qR [qi 1, qi 1]) (* x / (x + 1) *)
      val rCommon = RF.make qCtx (polyFromList qR [qi 1, qi 1], polyFromList qR [qi 1, qi 0, qi 1]) (* (x+1)/(x^2+1) *)

      (* P(T) = (T - 1/x)(T - x/(x+1)) *)
      val lin1 = polyFromList rfR [RF.neg qCtx rInvX, rfOne]
      val lin2 = polyFromList rfR [RF.neg qCtx rXOverXp1, rfOne]
      val linC = polyFromList rfR [RF.neg qCtx rCommon, rfOne]

      val pProd = PC.mul rfR (lin1, lin2)
      val p1 = PC.mul rfR (pProd, linC)
      val p2 = PC.mul rfR (polyFromList rfR [#fromInt rfR 2, rInvX], linC)
      val g = PC.gcd rfCtx (p1, p2)
      val pDeriv = PC.deriv rfR pProd

      val evalAt1OverX = PC.eval rfR (pProd, rInvX)
      val evalAtOne = PC.eval rfR (pProd, rfOne)
      val expectedAtOne = RF.mul qCtx (RF.sub qCtx (rfOne, rInvX), RF.sub qCtx (rfOne, rXOverXp1))
      val halfSum = RF.mul qCtx (#fromRational rfCtx (q (1, 2)), RF.add qCtx (rInvX, rXOverXp1))
    in
      Expect.eq Int.toString ("rf-F5-eval-exact", 4,
        fn () => RF.eval f5Ctx (x5OverXp1, 2));
      Expect.that ("rf-F9-eval-exact",
        #equal f9R (RF.eval f9Ctx (x3OverXmi, (1, 1)), (1, 2)));

      Expect.that ("rf-fieldCtx-props",
        #characteristic rfR = z 0 andalso
        #isCommutative rfR andalso
        #isZero rfR rfZero andalso
        not (#isZero rfR rfOne) andalso
        rfEq qCtx (#fromRational rfCtx (q (3, 4)),
                   RF.make qCtx (polyFromList qR [q (3, 4)], polyOne qR)));

      Expect.eq Int.toString ("rf-polyctx-deg", 2, fn () => PC.degree pProd);
      Expect.that ("rf-polyctx-eval-root",
        rfEq qCtx (evalAt1OverX, rfZero));
      Expect.that ("rf-polyctx-eval-1",
        rfEq qCtx (evalAtOne, expectedAtOne));
      Expect.that ("rf-polyctx-deriv-midpoint",
        rfEq qCtx (PC.eval rfR (pDeriv, halfSum), rfZero));
      Expect.that ("rf-polyctx-gcd-recovers-common",
        PC.degree g = 1 andalso
        rfEq qCtx (PC.eval rfR (g, rCommon), rfZero))
    end

  (* ---- 2. PowerSeries Construction, Precision, Arithmetic, Laurent ---- *)

  fun testPowerSeriesCore () =
    let
      val qR = #ring qCtx

      (* zero and precision *)
      val z0 = PS.zero 0
      val z5 = PS.zero 5
      val zNeg = PS.zero ~3

      (* fromCoeffs normalization *)
      val sNorm = PS.fromCoeffs qR
        {valuation = ~2, coeffs = Vector.fromList [qi 0, qi 0, qi 3, qi 0, qi 5]}
      val sAllZero = PS.fromCoeffs qR
        {valuation = 2, coeffs = Vector.fromList [qi 0, qi 0, qi 0]}

      (* fromPoly & truncation *)
      val p1 = polyFromList qR [qi 0, qi 0, qi 1, qi 2] (* x^2 + 2x^3 *)
      val sFromP = PS.fromPoly qR (p1, 5) (* 0 + 0x + x^2 + 2x^3 + 0x^4 + O(x^5) => val 2, relPrec 3 *)
      val pTrunc = PS.truncate qR sFromP

      (* s - s = O(x^(v + p)) *)
      val sSelfDiff = PS.sub qR (sNorm, sNorm)
      val sA = PS.fromCoeffs qR {valuation = 0, coeffs = Vector.fromList [qi 1, qi 2, qi 3, qi 4, qi 5]}
      val sB = PS.fromCoeffs qR {valuation = 0, coeffs = Vector.fromList [qi 10, qi 20, qi 30]}
      val sSum = PS.add qR (sA, sB)

      val sX1 = PS.fromCoeffs qR {valuation = 1, coeffs = Vector.fromList [qi 1, qi 2, qi 3, qi 4]} (* relPrec 4 *)
      val sX2 = PS.fromCoeffs qR {valuation = 2, coeffs = Vector.fromList [qi 5, qi 6]} (* relPrec 2 *)
      val sProd = PS.mul qR (sX1, sX2) (* val 3, relPrec 2 *)
      val sProdZero = PS.mul qR (PS.zero 3, sX2) (* O(x^5) *)

      (* chop *)
      val sChop = PS.chop qR (sA, 2) (* 3x^2 + 4x^3 + 5x^4 + O(x^5) *)
      val sChopAll = PS.chop qR (sB, 5)

      (* Precision narrowing via PS.add (s, PS.zero k) & shift via x^k *)
      val sNarrow = PS.add qR (sA, PS.zero 3)
      val xShift2 = PS.fromCoeffs qR {valuation = 2, coeffs = Vector.fromList [qi 1]}
      val sShifted = PS.mul qR (sA, xShift2) (* loses relPrec to min(5, 1) = 1 unless x^2 has full prec! *)
      val sShiftFull = PS.mul qR (sA, PS.fromCoeffs qR {valuation = 2, coeffs = Vector.fromList [qi 1, qi 0, qi 0, qi 0, qi 0]})

      (* Generic Laurent arithmetic over F_5 and F_7 *)
      fun checkLaurentField (lbl : string, ctx : 'a RC.field_ctx, c1 : 'a, c2 : 'a, c3 : 'a) : unit =
        let
          val r = #ring ctx
          val vfc = PS.valuedFieldCtx ctx
          val fld = #field vfc
          val s1 = PS.fromCoeffs r {valuation = ~2, coeffs = Vector.fromList [c1, c2, c3, c1, c2]}
          val s2 = PS.fromCoeffs r {valuation = ~1, coeffs = Vector.fromList [c2, c1, c3, c2, c1]}
          val one5 = PS.fromCoeffs r {valuation = 0, coeffs = Vector.fromList [#one r, #zero r, #zero r, #zero r, #zero r]}
          val s1Inv = PS.inv ctx s1
          val sDiv = PS.divF ctx (s1, s2)
          val pPos = powField fld (s1, 2)
          val pNeg = powField fld (s1, ~2)
          val pZero = powField fld (s1, 0)
        in
          Expect.that (lbl ^ "-add-sub-neg",
            serEq r (PS.sub r (PS.add r (s1, s2), s2), PS.add r (s1, PS.zero 3)) andalso
            serIsExactZeroTo (PS.add r (s1, PS.neg r s1), PS.valuation s1 + PS.relPrec s1));
          Expect.that (lbl ^ "-inv", serEq r (PS.mul r (s1, s1Inv), one5));
          Expect.that (lbl ^ "-divF", serEq r (PS.mul r (sDiv, s2),
            PS.fromCoeffs r {valuation = ~2, coeffs = Vector.fromList [c1, c2, c3, c1, c2]}));
          Expect.that (lbl ^ "-pow-pos-neg", serEq r (PS.mul r (pPos, pNeg), one5));
          Expect.that (lbl ^ "-pow-0",
            PS.valuation pZero = 0 andalso #equal r (PS.coeff r (pZero, 0), #one r))
        end

      (* Negative valuation Laurent series & inv / divF / pow *)
      val vfcQ = PS.valuedFieldCtx qCtx
      val rfQ = #ring (#field vfcQ)
      val sLaurent = PS.fromCoeffs qR
        {valuation = ~2, coeffs = Vector.fromList [qi 2, qi ~1, qi 3, qi 0, qi 1]}
      val sLInv = PS.inv qCtx sLaurent
      val sLUnit = PS.mul qR (sLaurent, sLInv)
      val sLPowNeg = powField (#field vfcQ) (sLaurent, ~2)
      val sLPowPos = powField (#field vfcQ) (sLaurent, 2)
      val sLPowZero = powField (#field vfcQ) (sLaurent, 0)
    in
      Expect.eq Int.toString ("ps-zero5-val", 5, fn () => PS.valuation z5);
      Expect.eq Int.toString ("ps-zero5-rel", 0, fn () => PS.relPrec z5);
      Expect.eq Int.toString ("ps-zeroNeg-val", ~3, fn () => PS.valuation zNeg);
      Expect.eq R.toString ("ps-zero5-coeff-lt", qi 0, fn () => PS.coeff qR (z5, 2));
      expectMathError ("ps-zero5-coeff-ge", MathError.Precision,
        fn () => PS.coeff qR (z5, 5));
      expectMathError ("ps-zero0-coeff-0", MathError.Precision,
        fn () => PS.coeff qR (z0, 0));

      Expect.eq Int.toString ("ps-norm-val", 0, fn () => PS.valuation sNorm);
      Expect.eq Int.toString ("ps-norm-rel", 3, fn () => PS.relPrec sNorm);
      Expect.that ("ps-allzero-norm", serIsExactZeroTo (sAllZero, 5));

      Expect.eq Int.toString ("ps-fromPoly-val", 2, fn () => PS.valuation sFromP);
      Expect.eq Int.toString ("ps-fromPoly-rel", 5, fn () => PS.relPrec sFromP);
      Expect.that ("ps-truncate-recovers", polyEq qR (pTrunc, p1));
      expectMathError ("ps-fromPoly-negprec", MathError.Domain,
        fn () => PS.fromPoly qR (p1, ~1));
      expectMathError ("ps-truncate-laurent-negval", MathError.Domain,
        fn () => PS.truncate qR sLaurent);

      Expect.that ("ps-self-sub-exact-zero", serIsExactZeroTo (sSelfDiff, 3));
      Expect.eq Int.toString ("ps-add-prec-min", 3,
        fn () => PS.valuation sSum + PS.relPrec sSum);
      Expect.eq R.toString ("ps-add-c2", qi 33, fn () => PS.coeff qR (sSum, 2));
      Expect.eq Int.toString ("ps-mul-val", 3, fn () => PS.valuation sProd);
      Expect.eq Int.toString ("ps-mul-rel", 2, fn () => PS.relPrec sProd);
      Expect.eq R.toString ("ps-mul-c3", qi 5, fn () => PS.coeff qR (sProd, 3));
      Expect.eq R.toString ("ps-mul-c4", qi 16, fn () => PS.coeff qR (sProd, 4));
      Expect.that ("ps-mul-zero", serIsExactZeroTo (sProdZero, 5));

      Expect.eq Int.toString ("ps-chop-val", 2, fn () => PS.valuation sChop);
      Expect.eq Int.toString ("ps-chop-rel", 3, fn () => PS.relPrec sChop);
      Expect.eq R.toString ("ps-chop-c2", qi 3, fn () => PS.coeff qR (sChop, 2));
      Expect.eq Int.toString ("ps-chop-all-rel0", 0, fn () => PS.relPrec sChopAll);
      Expect.eq Int.toString ("ps-narrow-prec", 3, fn () => PS.relPrec sNarrow);
      Expect.eq Int.toString ("ps-shift-val", 2, fn () => PS.valuation sShiftFull);
      Expect.eq Int.toString ("ps-shift-rel", 5, fn () => PS.relPrec sShiftFull);
      Expect.eq Int.toString ("ps-shift-narrow-rel", 1, fn () => PS.relPrec sShifted);

      checkLaurentField ("ps-laurent-F5", f5Ctx, 2, 3, 4);
      checkLaurentField ("ps-laurent-F7", f7Ctx, 3, 5, 2);

      Expect.eq Int.toString ("ps-laurent-inv-val", 2, fn () => PS.valuation sLInv);
      Expect.eq Int.toString ("ps-laurent-inv-rel", 5, fn () => PS.relPrec sLInv);
      Expect.eq Int.toString ("ps-laurent-unit-val", 0, fn () => PS.valuation sLUnit);
      Expect.eq R.toString ("ps-laurent-unit-c0", qi 1, fn () => PS.coeff qR (sLUnit, 0));
      Expect.that ("ps-laurent-unit-higher-0",
        List.all (fn k => R.isZero (PS.coeff qR (sLUnit, k))) [1, 2, 3, 4]);
      Expect.that ("ps-laurent-pow-neg2",
        serEq qR (PS.mul qR (sLPowPos, sLPowNeg),
                  PS.fromCoeffs qR {valuation = 0, coeffs = Vector.fromList [qi 1, qi 0, qi 0, qi 0, qi 0]}));
      Expect.that ("ps-laurent-pow-0",
        PS.valuation sLPowZero = 0 andalso #equal qR (PS.coeff qR (sLPowZero, 0), qi 1));
      Expect.that ("ps-laurent-divF",
        serEq qR (PS.divF qCtx (sLaurent, sLaurent),
                  PS.fromCoeffs qR {valuation = 0, coeffs = Vector.fromList [qi 1, qi 0, qi 0, qi 0, qi 0]}));
      expectMathError ("ps-inv-zero", MathError.DivByZero, fn () => PS.inv qCtx (PS.zero 2));
      expectMathError ("ps-div-zero", MathError.DivByZero, fn () => PS.divF qCtx (sA, PS.zero 3));

      (* valuedFieldCtx exact constant preservation *)
      let
        val sExactOne = #one rfQ
        val sExactZero = #zero rfQ
        val sExactInt = #fromInt rfQ 7
        val sExactRat = #fromRational (#field vfcQ) (q (5, 3))
        val sTest = PS.fromCoeffs qR {valuation = 0, coeffs = Vector.fromList [qi 1, qi 2, qi 3, qi 4]}
        val sPlusOne = PS.add qR (sTest, sExactOne)
        val sMulInt = PS.mul qR (sTest, sExactInt)
        val sPlusRat = PS.add qR (sTest, sExactRat)
        (* ExactConst + negative-absPrec Laurent series: b = x^-3 + O(x^-1) *)
        val sNegAbs = PS.fromCoeffs qR {valuation = ~3, coeffs = Vector.fromList [qi 1, qi 0]}
      in
        Expect.eq Int.toString ("ps-vfc-add-one-prec", 4, fn () => PS.relPrec sPlusOne);
        Expect.eq R.toString ("ps-vfc-add-one-c0", qi 2, fn () => PS.coeff qR (sPlusOne, 0));
        Expect.eq Int.toString ("ps-vfc-mul-int-prec", 4, fn () => PS.relPrec sMulInt);
        Expect.eq R.toString ("ps-vfc-mul-int-c1", qi 14, fn () => PS.coeff qR (sMulInt, 1));
        Expect.eq Int.toString ("ps-vfc-add-rat-prec", 4, fn () => PS.relPrec sPlusRat);
        Expect.eq R.toString ("ps-vfc-add-rat-c0", q (8, 3), fn () => PS.coeff qR (sPlusRat, 0));
        Expect.that ("ps-vfc-add-zero-preserves", serEq qR (PS.add qR (sTest, sExactZero), sTest));
        Expect.that ("ps-vfc-exactconst-negabs-add",
          serEq qR (PS.add qR (sExactOne, sNegAbs), sNegAbs));
        Expect.that ("ps-vfc-exactconst-negabs-sub-r",
          serEq qR (PS.sub qR (sNegAbs, sExactOne), sNegAbs));
        Expect.that ("ps-vfc-exactconst-negabs-sub-l",
          serEq qR (PS.sub qR (sExactOne, sNegAbs), PS.neg qR sNegAbs));
        Expect.that ("ps-vfc-valuation-nonzero", #valuation vfcQ sLaurent = SOME ~2);
        Expect.that ("ps-vfc-valuation-zero", #valuation vfcQ (PS.zero 4) = NONE);
        Expect.that ("ps-vfc-precision-trunc", #precision vfcQ sTest = SOME 4);
        Expect.that ("ps-vfc-precision-exact", #precision vfcQ sExactOne = NONE)
      end
    end

  fun testPowerSeriesCalculusAndTransforms () =
    let
      val qR = #ring qCtx
      val f5R = #ring f5Ctx
      val f7R = #ring f7Ctx

      (* deriv & intFormal over Q *)
      val sLau = PS.fromCoeffs qR
        {valuation = ~2, coeffs = Vector.fromList [qi 1, qi 0, qi 3, qi 4, qi 5]} (* x^-2 + 3 + 4x + 5x^2 + O(x^3) *)
      val dLau = PS.deriv qR sLau (* -2x^-3 + 4 + 10x + O(x^2) *)
      val iLau = PS.intFormal qCtx dLau (* x^-2 + 0 + 4x + 5x^2 + O(x^3) *)

      val sResM1 = PS.fromCoeffs qR {valuation = ~1, coeffs = Vector.fromList [qi 1, qi 2]}

      (* deriv & intFormal over F_5 *)
      val sF5 = PS.fromCoeffs f5R {valuation = 0, coeffs = Vector.fromList [2, 3, 1, 4, 0, 2]}
      val dF5 = PS.deriv f5R sF5 (* 3 + 2x + 2x^2 + 0x^3 + 0x^4 + O(x^5) *)
      val sF5IntOk = PS.fromCoeffs f5R {valuation = 0, coeffs = Vector.fromList [1, 2, 3, 4]}
      val sF5IntBad = PS.fromCoeffs f5R {valuation = 4, coeffs = Vector.fromList [2, 1]}

      (* compose over Q & F_7 *)
      val fComp = PS.fromCoeffs qR {valuation = ~1, coeffs = Vector.fromList [qi 1, qi 2, qi 1, qi 3, qi 0]}
      val gComp = PS.fromCoeffs qR {valuation = 1, coeffs = Vector.fromList [qi 1, qi 1, qi 0, qi 0]}
      val fg = PS.compose qCtx (fComp, gComp)
      (* f(g(x)) = 1/(x+x^2) + 2 + (x+x^2) + 3(x+x^2)^2 + O(x^3) *)
      (* 1/(x+x^2) = x^-1 * (1 - x + x^2 - x^3 + ...) *)
      val fBadG = PS.fromCoeffs qR {valuation = 0, coeffs = Vector.fromList [qi 1, qi 1, qi 1]}

      (* reverse (serreverse) over Q, F_5, F_7 *)
      val xQ = PS.fromCoeffs qR {valuation = 1, coeffs = Vector.fromList [qi 1, qi 0, qi 0, qi 0, qi 0, qi 0, qi 0]}
      val fRevQ = PS.fromCoeffs qR {valuation = 1, coeffs = Vector.fromList [qi 2, qi ~3, qi 1, qi 0, qi 4, qi ~1, qi 0]}
      val gRevQ = PS.reverse qCtx fRevQ
      val fgQ = PS.compose qCtx (fRevQ, gRevQ)
      val gfQ = PS.compose qCtx (gRevQ, fRevQ)

      val xF7 = PS.fromCoeffs f7R {valuation = 1, coeffs = Vector.fromList [1, 0, 0, 0, 0, 0, 0]}
      val fRevF7 = PS.fromCoeffs f7R {valuation = 1, coeffs = Vector.fromList [2, 3, 0, 1, 5, 4, 2]}
      val gRevF7 = PS.reverse f7Ctx fRevF7
      val fgF7 = PS.compose f7Ctx (fRevF7, gRevF7)
      val gfF7 = PS.compose f7Ctx (gRevF7, fRevF7)

      val xF5 = PS.fromCoeffs f5R {valuation = 1, coeffs = Vector.fromList [1, 0, 0, 0, 0, 0]}
      val fRevF5 = PS.fromCoeffs f5R {valuation = 1, coeffs = Vector.fromList [3, 2, 4, 1, 0, 2]}
      val gRevF5 = PS.reverse f5Ctx fRevF5
      val fgF5 = PS.compose f5Ctx (fRevF5, gRevF5)
      val gfF5 = PS.compose f5Ctx (gRevF5, fRevF5)

      (* convol (Hadamard) *)
      val geom = PS.fromCoeffs qR {valuation = 0, coeffs = Vector.fromList [qi 1, qi 1, qi 1, qi 1, qi 1]}
      val sConvA = PS.fromCoeffs qR {valuation = 0, coeffs = Vector.fromList [qi 1, qi 2, qi 3, qi 4, qi 5]}
      val sConvId = PS.convol qR (sConvA, geom)
      val sConvSq = PS.convol qR (sConvA, sConvA)

      (* laplace & taylor *)
      val rfFib = RF.make qCtx (polyOne qR, polyFromList qR [qi 1, qi ~1, qi ~1]) (* 1/(1 - x - x^2) *)
      val serFib = PS.taylor qCtx (rfFib, 8)

      val rfLau = RF.make qCtx (polyFromList qR [qi 1, qi 2], polyFromList qR [qi 0, qi 0, qi 1, qi 1]) (* (1+2x)/(x^2(1+x)) *)
      val serLau = PS.taylor qCtx (rfLau, 6)

      val rfF7 = RF.make f7Ctx (polyFromList f7R [1, 2], polyFromList f7R [1, 4, 1]) (* (1+2x)/(1+4x+x^2) *)
      val serF7 = PS.taylor f7Ctx (rfF7, 8)
      val numF7Ser = PS.fromPoly f7R (RF.numerator rfF7, 8)
      val denF7Ser = PS.fromPoly f7R (RF.denominator rfF7, 8)

      (* exp(x) -> laplace(exp(x)) = 1/(1-x) *)
      val xSmall = PS.fromCoeffs qR {valuation = 1, coeffs = Vector.fromList [qi 1, qi 0, qi 0, qi 0, qi 0, qi 0]}
      val expX = PS.exp qCtx xSmall
      val lapExp = PS.laplace qR expX
    in
      Expect.eq Int.toString ("ps-deriv-laurent-val", ~3, fn () => PS.valuation dLau);
      Expect.eq R.toString ("ps-deriv-laurent-cm3", qi ~2, fn () => PS.coeff qR (dLau, ~3));
      Expect.eq R.toString ("ps-deriv-laurent-c0", qi 4, fn () => PS.coeff qR (dLau, 0));
      Expect.eq R.toString ("ps-deriv-laurent-c1", qi 10, fn () => PS.coeff qR (dLau, 1));
      Expect.eq R.toString ("ps-intFormal-cm2", qi 1, fn () => PS.coeff qR (iLau, ~2));
      Expect.eq R.toString ("ps-intFormal-c0", qi 0, fn () => PS.coeff qR (iLau, 0));
      Expect.eq R.toString ("ps-intFormal-c1", qi 4, fn () => PS.coeff qR (iLau, 1));
      Expect.eq R.toString ("ps-intFormal-c2", qi 5, fn () => PS.coeff qR (iLau, 2));
      expectMathError ("ps-intFormal-res-m1", MathError.Domain,
        fn () => PS.intFormal qCtx sResM1);

      Expect.eq Int.toString ("ps-F5-deriv-c4-zero", 0, fn () => PS.coeff f5R (dF5, 4));
      Expect.that ("ps-F5-intFormal-ok",
        serEq f5R (PS.deriv f5R (PS.intFormal f5Ctx sF5IntOk), sF5IntOk));
      expectMathError ("ps-F5-intFormal-charp-div0", MathError.DivByZero,
        fn () => PS.intFormal f5Ctx sF5IntBad);

      Expect.eq Int.toString ("ps-compose-laurent-val", ~1, fn () => PS.valuation fg);
      Expect.eq R.toString ("ps-compose-laurent-cm1", qi 1, fn () => PS.coeff qR (fg, ~1));
      Expect.eq R.toString ("ps-compose-laurent-c0", qi 1, fn () => PS.coeff qR (fg, 0));
      Expect.eq R.toString ("ps-compose-laurent-c1", qi 2, fn () => PS.coeff qR (fg, 1));
      expectMathError ("ps-compose-val0", MathError.Domain,
        fn () => PS.compose qCtx (fComp, fBadG));
      expectMathError ("ps-compose-laurent-zero-g", MathError.DivByZero,
        fn () => PS.compose qCtx (fComp, PS.zero 3));

      Expect.that ("ps-reverse-Q-fg", serEq qR (fgQ, xQ));
      Expect.that ("ps-reverse-Q-gf", serEq qR (gfQ, xQ));
      Expect.that ("ps-reverse-F7-fg", serEq f7R (fgF7, xF7));
      Expect.that ("ps-reverse-F7-gf", serEq f7R (gfF7, xF7));
      Expect.that ("ps-reverse-F5-fg", serEq f5R (fgF5, xF5));
      Expect.that ("ps-reverse-F5-gf", serEq f5R (gfF5, xF5));
      expectMathError ("ps-reverse-val0", MathError.Domain,
        fn () => PS.reverse qCtx fBadG);
      expectMathError ("ps-reverse-val2", MathError.Domain,
        fn () => PS.reverse qCtx (PS.fromCoeffs qR {valuation = 2, coeffs = Vector.fromList [qi 1, qi 2]}));
      expectMathError ("ps-reverse-zero", MathError.Precision,
        fn () => PS.reverse qCtx (PS.zero 1));

      Expect.that ("ps-convol-id", serEq qR (sConvId, sConvA));
      Expect.that ("ps-convol-squares",
        serToCoeffs qR sConvSq = [qi 1, qi 4, qi 9, qi 16, qi 25]);
      (* Regression: PowerSeries.convol preserves non-commutative order for (Trunc, ExactConst) *)
      let
        type q4 = R.t * R.t * R.t * R.t
        val qZero : q4 = (R.zero, R.zero, R.zero, R.zero)
        val qOne : q4 = (R.one, R.zero, R.zero, R.zero)
        val qI : q4 = (R.zero, R.one, R.zero, R.zero)
        val qJ : q4 = (R.zero, R.zero, R.one, R.zero)
        val qK : q4 = (R.zero, R.zero, R.zero, R.one)
        val qNegK : q4 = (R.zero, R.zero, R.zero, R.~ R.one)
        fun qEq ((a0, b0, c0, d0) : q4, (a1, b1, c1, d1) : q4) =
          a0 = a1 andalso b0 = b1 andalso c0 = c1 andalso d0 = d1
        fun qIsZero x = qEq (x, qZero)
        fun qAdd ((a0, b0, c0, d0) : q4, (a1, b1, c1, d1) : q4) : q4 =
          (R.+ (a0, a1), R.+ (b0, b1), R.+ (c0, c1), R.+ (d0, d1))
        fun qSub ((a0, b0, c0, d0) : q4, (a1, b1, c1, d1) : q4) : q4 =
          (R.- (a0, a1), R.- (b0, b1), R.- (c0, c1), R.- (d0, d1))
        fun qNeg ((a0, b0, c0, d0) : q4) : q4 =
          (R.~ a0, R.~ b0, R.~ c0, R.~ d0)
        fun qMul ((a0, b0, c0, d0) : q4, (a1, b1, c1, d1) : q4) : q4 =
          (R.- (R.- (R.- (R.* (a0, a1), R.* (b0, b1)), R.* (c0, c1)), R.* (d0, d1)),
           R.- (R.+ (R.+ (R.* (a0, b1), R.* (b0, a1)), R.* (c0, d1)), R.* (d0, c1)),
           R.+ (R.- (R.+ (R.* (a0, c1), R.* (c0, a1)), R.* (b0, d1)), R.* (d0, b1)),
           R.+ (R.- (R.+ (R.* (a0, d1), R.* (d0, a1)), R.* (c0, b1)), R.* (b0, c1)))
        fun qInv (a0, b0, c0, d0) : q4 =
          let
            val n2 = R.+ (R.+ (R.* (a0, a0), R.* (b0, b0)), R.+ (R.* (c0, c0), R.* (d0, d0)))
          in
            (R./ (a0, n2), R./ (R.~ b0, n2), R./ (R.~ c0, n2), R./ (R.~ d0, n2))
          end
        fun qCmp ((a0, b0, c0, d0) : q4, (a1, b1, c1, d1) : q4) =
          case R.compare (a0, a1) of
            EQUAL =>
              (case R.compare (b0, b1) of
                 EQUAL =>
                   (case R.compare (c0, c1) of
                      EQUAL => R.compare (d0, d1)
                    | ord => ord)
               | ord => ord)
          | ord => ord
        val quatRing : q4 RC.ring_ctx = {
          name = "H_Q",
          isCommutative = false,
          characteristic = IntInf.fromInt 0,
          zero = qZero,
          one = qOne,
          isZero = qIsZero,
          equal = qEq,
          compare = qCmp,
          toString = fn _ => "q4",
          add = qAdd,
          sub = qSub,
          neg = qNeg,
          mul = qMul,
          fromInt = fn n => (R.fromIntInf n, R.zero, R.zero, R.zero),
          invOpt = fn x => if qIsZero x then NONE else SOME (qInv x)
        }
        val quatField : q4 RC.field_ctx = {
          ring = quatRing,
          inv = qInv,
          divF = fn (x, y) => qMul (x, qInv y),
          fromRational = fn r => (r, R.zero, R.zero, R.zero)
        }
        val quatVfc = PS.valuedFieldCtx quatField
        val exactZeroQ = #zero (#ring (#field quatVfc))
        val sTruncI = PS.fromCoeffs quatRing {valuation = 0, coeffs = Vector.fromList [qI, qOne]}
        val sTruncJ = PS.fromCoeffs quatRing {valuation = 0, coeffs = Vector.fromList [qJ, qOne]}
        val exactConstJ = PS.compose quatField (sTruncJ, exactZeroQ)
        val cIJ = PS.convol quatRing (sTruncI, exactConstJ)
        val cJI = PS.convol quatRing (exactConstJ, sTruncI)
      in
        Expect.that ("ps-convol-noncomm-trunc-exact",
          qEq (PS.coeff quatRing (cIJ, 0), qK) andalso
          qEq (PS.coeff quatRing (cJI, 0), qNegK))
      end;

      Expect.that ("ps-taylor-fib",
        serToCoeffs qR serFib = [qi 1, qi 1, qi 2, qi 3, qi 5, qi 8, qi 13, qi 21]);
      Expect.eq Int.toString ("ps-taylor-laurent-val", ~2, fn () => PS.valuation serLau);
      Expect.eq Int.toString ("ps-taylor-laurent-rel", 6, fn () => PS.relPrec serLau);
      Expect.that ("ps-taylor-laurent-coeffs",
        serToCoeffs qR serLau = [qi 1, qi 1, qi ~1, qi 1, qi ~1, qi 1]);
      Expect.that ("ps-taylor-F7-check",
        serEq f7R (PS.mul f7R (serF7, denF7Ser), numF7Ser));
      expectMathError ("ps-taylor-negprec", MathError.Domain,
        fn () => PS.taylor qCtx (rfFib, ~1));

      Expect.that ("ps-laplace-exp",
        serToCoeffs qR lapExp = [qi 1, qi 1, qi 1, qi 1, qi 1, qi 1, qi 1]);
      expectMathError ("ps-laplace-negval", MathError.Domain,
        fn () => PS.laplace qR sLau)
    end

  (* ---- 3. Transcendentals & Dependency Recovery ---- *)

  fun testPowerSeriesTranscendentals () =
    let
      val qR = #ring qCtx
      val f5R = #ring f5Ctx
      val f7R = #ring f7Ctx

      val uQ = PS.fromCoeffs qR {valuation = 0, coeffs = Vector.fromList [qi 1, qi 1, qi 2, qi ~1, qi 0, qi 3, qi 0, qi 0]}
      val logU = PS.log qCtx uQ
      val expLogU = PS.exp qCtx logU

      val aQ = PS.fromCoeffs qR {valuation = 1, coeffs = Vector.fromList [qi 1, q (~1, 2), q (1, 3), qi 0, qi 0, qi 0, qi 0]}
      val bQ = PS.fromCoeffs qR {valuation = 1, coeffs = Vector.fromList [qi ~2, qi 1, qi 0, q (1, 4), qi 0, qi 0, qi 0]}
      val logExpA = PS.log qCtx (PS.exp qCtx aQ)

      (* exp(a + b) = exp(a) * exp(b) *)
      val expSum = PS.exp qCtx (PS.add qR (aQ, bQ))
      val expProd = PS.mul qR (PS.exp qCtx aQ, PS.exp qCtx bQ)

      (* sqrt over Q: 1 + x, 4x^2(1 + x + 2x^2), 9/4 * x^-2 * (1 + 2x) *)
      val s1pX = PS.fromCoeffs qR {valuation = 0, coeffs = Vector.fromList [qi 1, qi 1, qi 0, qi 0, qi 0, qi 0, qi 0, qi 0]}
      val sq1pX = PS.sqrt qCtx s1pX

      val sEvenPos = PS.fromCoeffs qR {valuation = 2, coeffs = Vector.fromList [qi 4, qi 4, qi 8, qi 0, qi 0, qi 0]}
      val sqEvenPos = PS.sqrt qCtx sEvenPos

      val sEvenNeg = PS.fromCoeffs qR {valuation = ~2, coeffs = Vector.fromList [q (9, 4), q (9, 2), qi 0, qi 0, qi 0]}
      val sqEvenNeg = PS.sqrt qCtx sEvenNeg

      (* sqrt over F_7 (non-unit square 2 = 3^2 mod 7, even valuation 2) *)
      val sF7Sq = PS.fromCoeffs f7R {valuation = 2, coeffs = Vector.fromList [2, 6, 3, 1, 4, 0]}
      val sqF7 = PS.sqrt f7Ctx sF7Sq

      (* sqrt over F_5 (4 = 2^2 mod 5) *)
      val sF5Sq = PS.fromCoeffs f5R {valuation = 0, coeffs = Vector.fromList [4, 1, 2, 3, 0, 1]}
      val sqF5 = PS.sqrt f5Ctx sF5Sq

      (* Non-squares & bad chars *)
      val sNonSqQ = PS.fromCoeffs qR {valuation = 0, coeffs = Vector.fromList [qi 2, qi 1, qi 0, qi 0]}
      val sNonSqF7 = PS.fromCoeffs f7R {valuation = 0, coeffs = Vector.fromList [3, 1, 0, 0]}
      val sOddVal = PS.fromCoeffs qR {valuation = 1, coeffs = Vector.fromList [qi 1, qi 2, qi 3, qi 4]}
      val sF2 = PS.fromCoeffs (#ring f2Ctx) {valuation = 0, coeffs = Vector.fromList [1, 1, 0, 1]}
    in
      Expect.that ("ps-exp-log-Q", serEq qR (expLogU, uQ));
      Expect.that ("ps-log-exp-Q", serEq qR (logExpA, aQ));
      Expect.that ("ps-exp-hom", serEq qR (expSum, expProd));

      Expect.that ("ps-sqrt-1px-Q", serEq qR (PS.mul qR (sq1pX, sq1pX), s1pX));
      Expect.eq Int.toString ("ps-sqrt-even-pos-val", 1, fn () => PS.valuation sqEvenPos);
      Expect.that ("ps-sqrt-even-pos-sq", serEq qR (PS.mul qR (sqEvenPos, sqEvenPos), sEvenPos));
      Expect.eq Int.toString ("ps-sqrt-even-neg-val", ~1, fn () => PS.valuation sqEvenNeg);
      Expect.that ("ps-sqrt-even-neg-sq", serEq qR (PS.mul qR (sqEvenNeg, sqEvenNeg), sEvenNeg));
      Expect.eq Int.toString ("ps-sqrt-F7-val", 1, fn () => PS.valuation sqF7);
      Expect.that ("ps-sqrt-F7-sq", serEq f7R (PS.mul f7R (sqF7, sqF7), sF7Sq));
      Expect.that ("ps-sqrt-F5-sq", serEq f5R (PS.mul f5R (sqF5, sqF5), sF5Sq));

      expectMathError ("ps-exp-const-domain", MathError.Domain, fn () => PS.exp qCtx uQ);
      expectMathError ("ps-exp-F7-charp", MathError.DivByZero,
        fn () => PS.exp f7Ctx (PS.fromCoeffs f7R {valuation = 1, coeffs = Vector.fromList [1, 2, 3, 4, 5, 6, 1, 2]}));
      expectMathError ("ps-exp-F5-x5-charp", MathError.DivByZero,
        fn () => PS.exp f5Ctx (PS.fromCoeffs f5R {valuation = 5, coeffs = Vector.fromList [1, 0, 0, 0, 0, 0]}));
      expectMathError ("ps-log-not1-domain", MathError.Domain, fn () => PS.log qCtx sNonSqQ);
      expectMathError ("ps-log-val1-domain", MathError.Domain, fn () => PS.log qCtx aQ);
      expectMathError ("ps-log-F7-charp", MathError.DivByZero,
        fn () => PS.log f7Ctx (PS.fromCoeffs f7R {valuation = 0, coeffs = Vector.fromList [1, 2, 3, 4, 5, 6, 1, 2]}));
      expectMathError ("ps-log-F5-1px5-charp", MathError.DivByZero,
        fn () => PS.log f5Ctx (PS.fromCoeffs f5R {valuation = 0, coeffs = Vector.fromList [1, 0, 0, 0, 0, 1]}));

      expectMathError ("ps-sqrt-odd-val", MathError.Domain, fn () => PS.sqrt qCtx sOddVal);
      expectMathError ("ps-sqrt-nonsquare-Q", MathError.Domain, fn () => PS.sqrt qCtx sNonSqQ);
      expectMathError ("ps-sqrt-nonsquare-F7", MathError.Domain, fn () => PS.sqrt f7Ctx sNonSqF7);
      expectMathError ("ps-sqrt-char2", MathError.Domain, fn () => PS.sqrt f2Ctx sF2)
    end

  fun testPowerSeriesDependencies () =
    (let
      val qR = #ring qCtx
      val f7R = #ring f7Ctx

      fun evalAlgRelation (ctx : 'a RC.field_ctx) (rel : 'a PC.poly vector, s : 'a PS.ser) : bool =
        let
          val r = #ring ctx
          val prec = PS.valuation s + PS.relPrec s
          val nonZeroRel = Vector.exists (fn p => Vector.length (PC.normalize r p) > 0) rel
          val d = Vector.length rel - 1
          fun horner (j : int, acc : 'a PS.ser) : 'a PS.ser =
            if j < 0 then acc
            else
              let
                val pj = PS.fromPoly r (Vector.sub (rel, j), prec)
              in
                horner (j - 1, PS.add r (PS.mul r (acc, s), pj))
              end
          val res = if d < 0 then PS.zero prec else horner (d, PS.zero prec)
        in
          nonZeroRel andalso PS.relPrec res = 0 andalso PS.valuation res >= prec
        end

      fun evalDiffRelation (ctx : 'a RC.field_ctx) (rel : 'a PC.poly vector, s : 'a PS.ser) : bool =
        let
          val r = #ring ctx
          val ord = Vector.length rel - 1
          val nonTrivHighest =
            ord >= 1 andalso Vector.length (PC.normalize r (Vector.sub (rel, ord))) > 0
          val targetPrec = PS.valuation s + PS.relPrec s - ord
          fun step (k : int, sk : 'a PS.ser, acc : 'a PS.ser) : 'a PS.ser =
            if k > ord then acc
            else
              let
                val pk = PS.fromPoly r (Vector.sub (rel, k), targetPrec)
                val term = PS.mul r (pk, sk)
              in
                step (k + 1, PS.deriv r sk, PS.add r (acc, term))
              end
          val res = step (0, s, PS.zero targetPrec)
        in
          nonTrivHighest andalso
          targetPrec > PS.valuation s andalso
          PS.relPrec res = 0 andalso
          PS.valuation res >= targetPrec
        end

      (* 1. sqrt(1 + x) over Q and F_7 *)
      val sqrt1pxQ = PS.sqrt qCtx
        (PS.fromCoeffs qR {valuation = 0, coeffs = Vector.fromList (qi 1 :: qi 1 :: List.tabulate (10, fn _ => qi 0))})

      val sqrt1pxF7 = PS.sqrt f7Ctx
        (PS.fromCoeffs f7R {valuation = 0, coeffs = Vector.fromList (1 :: 1 :: List.tabulate (10, fn _ => 0))})

      (* 2. Catalan series C(x) = (1 - sqrt(1 - 4x)) / (2x) satisfying x*C^2 - C + 1 = 0 *)
      val psR = #ring (#field (PS.valuedFieldCtx qCtx))
      val oneM4x = PS.fromCoeffs qR
        {valuation = 0, coeffs = Vector.fromList (qi 1 :: qi ~4 :: List.tabulate (14, fn _ => qi 0))}
      val sqrt1M4x = PS.sqrt qCtx oneM4x
      val oneMinusSqrt = PS.sub qR (#one psR, sqrt1M4x)
      val twoX = PS.fromCoeffs qR {valuation = 1, coeffs = Vector.fromList (qi 2 :: List.tabulate (15, fn _ => qi 0))}
      val catalan = PS.divF qCtx (oneMinusSqrt, twoX)

      (* 3. Cubic algebraic series: y^3 + x*y - 1 = 0 via Newton iteration *)
      val xSer16 = PS.fromCoeffs qR {valuation = 1, coeffs = Vector.fromList (qi 1 :: List.tabulate (15, fn _ => qi 0))}
      val oneSer16 = PS.fromCoeffs qR {valuation = 0, coeffs = Vector.fromList (qi 1 :: List.tabulate (15, fn _ => qi 0))}
      fun newtonCubic (0, y) = y
        | newtonCubic (k, y) =
            let
              val y2 = PS.mul qR (y, y)
              val y3 = PS.mul qR (y2, y)
              val f = PS.sub qR (PS.add qR (y3, PS.mul qR (xSer16, y)), oneSer16)
              val df = PS.add qR (PS.mul qR (#fromInt psR 3, y2), xSer16)
            in
              newtonCubic (k - 1, PS.sub qR (y, PS.divF qCtx (f, df)))
            end
      val cubicY = newtonCubic (5, oneSer16)

      (* 4. exp(x) -> diffDep order 1, coeffDeg 0; algDep NONE *)
      val xSer15 = PS.fromCoeffs qR {valuation = 1, coeffs = Vector.fromList (qi 1 :: List.tabulate (14, fn _ => qi 0))}
      val expX = PS.exp qCtx xSer15

      (* 5. sin(x) and cos(x) -> y'' + y = 0 *)
      fun fact (n : int) : IntInf.int =
        if n <= 1 then z 1 else IntInf.* (z n, fact (n - 1))
      val cosX = PS.fromCoeffs qR
        {valuation = 0,
         coeffs = Vector.tabulate (12, fn k =>
           if k mod 2 = 1 then qi 0
           else if (k div 2) mod 2 = 0 then R.make (z 1, fact k)
           else R.make (z ~1, fact k))}
      val sinX = PS.fromCoeffs qR
        {valuation = 1,
         coeffs = Vector.tabulate (11, fn k =>
           if k mod 2 = 1 then qi 0
           else if (k div 2) mod 2 = 0 then R.make (z 1, fact (k + 1))
           else R.make (z ~1, fact (k + 1)))}

      (* 6. Airy ODE y'' - x*y = 0: y = sum_{m>=0} c_m x^(3m) *)
      val airyCoeffs =
        let
          fun build (m, cm, acc) =
            if m > 4 then Vector.fromList (List.rev acc)
            else
              let
                val nextCm =
                  #divF qCtx (cm, qi ((3 * m + 3) * (3 * m + 2)))
              in
                build (m + 1, nextCm, qi 0 :: qi 0 :: cm :: acc)
              end
        in
          build (0, qi 1, [])
        end
      val airyY = PS.fromCoeffs qR {valuation = 0, coeffs = airyCoeffs}

      (* 7. exp(x^2) has no order 1, coeffDeg 0 ODE, but does have order 1, coeffDeg 1 (y' - 2x*y = 0) *)
      val x2Ser10 = PS.fromCoeffs qR {valuation = 2, coeffs = Vector.fromList (qi 1 :: List.tabulate (8, fn _ => qi 0))}
      val expX2 = PS.exp qCtx x2Ser10

      (* Short series & positive-valuation precision errors *)
      val shortSer = PS.fromCoeffs qR {valuation = 0, coeffs = Vector.fromList [qi 1, qi 1]}
      val x10Exp =
        PS.mul qR
          (PS.fromCoeffs qR {valuation = 10, coeffs = Vector.fromList (qi 1 :: List.tabulate (5, fn _ => qi 0))},
           PS.exp qCtx (PS.fromCoeffs qR {valuation = 1, coeffs = Vector.fromList (qi 1 :: List.tabulate (4, fn _ => qi 0))}))
      fun checkAlg (label, ctx, s, pd, cd) =
        (case PS.algDep ctx {series = s, polyDeg = pd, coeffDeg = cd} of
           SOME rel => evalAlgRelation ctx (rel, s)
         | NONE => false)
        handle MathError.Error {oper, msg, ...} =>
          (Expect.fail (label ^ " (" ^ Int.toString (PS.valuation s) ^ "," ^ Int.toString (PS.relPrec s) ^ "): " ^ oper ^ " - " ^ msg); false)

      fun checkAlgNone (label, ctx, s, pd, cd) =
        (PS.algDep ctx {series = s, polyDeg = pd, coeffDeg = cd} = NONE)
        handle MathError.Error {oper, msg, ...} =>
          (Expect.fail (label ^ " (" ^ Int.toString (PS.valuation s) ^ "," ^ Int.toString (PS.relPrec s) ^ "): " ^ oper ^ " - " ^ msg); false)
    in
      Expect.that ("ps-algDep-sqrt-Q",
        case PS.algDep qCtx {series = sqrt1pxQ, polyDeg = 2, coeffDeg = 1} of
          SOME rel =>
            evalAlgRelation qCtx (rel, sqrt1pxQ) andalso
            Vector.length rel = 3 andalso
            Vector.length (PC.normalize qR (Vector.sub (rel, 1))) = 0 andalso
            polyEq qR (Vector.sub (rel, 0),
                       PC.neg qR (PC.mul qR (polyFromList qR [qi 1, qi 1], Vector.sub (rel, 2))))
        | NONE => false);
      Expect.that ("ps-algDep-sqrt-F7", checkAlg ("sqrtF7", f7Ctx, sqrt1pxF7, 2, 1));
      Expect.that ("ps-algDep-catalan", checkAlg ("catalan", qCtx, catalan, 2, 1));
      Expect.that ("ps-algDep-cubic", checkAlg ("cubic", qCtx, cubicY, 3, 1));
      Expect.that ("ps-algDep-exp-NONE", checkAlgNone ("expNone", qCtx, expX, 2, 2));
      expectMathError ("ps-algDep-neg-deg", MathError.Domain,
        fn () => PS.algDep qCtx {series = sqrt1pxQ, polyDeg = ~1, coeffDeg = 1});
      expectMathError ("ps-algDep-short-prec", MathError.Precision,
        fn () => PS.algDep qCtx {series = shortSer, polyDeg = 2, coeffDeg = 2});

      Expect.that ("ps-diffDep-exp",
        case PS.diffDep qCtx {series = expX, order = 1, coeffDeg = 0} of
          SOME rel =>
            evalDiffRelation qCtx (rel, expX) andalso
            Vector.length rel = 2 andalso
            polyEq qR (PC.add qR (Vector.sub (rel, 0), Vector.sub (rel, 1)), polyZero ())
        | NONE => false);
      Expect.that ("ps-diffDep-cos",
        case PS.diffDep qCtx {series = cosX, order = 2, coeffDeg = 0} of
          SOME rel => evalDiffRelation qCtx (rel, cosX) | NONE => false);
      Expect.that ("ps-diffDep-sin",
        case PS.diffDep qCtx {series = sinX, order = 2, coeffDeg = 0} of
          SOME rel => evalDiffRelation qCtx (rel, sinX) | NONE => false);
      Expect.that ("ps-diffDep-airy",
        case PS.diffDep qCtx {series = airyY, order = 2, coeffDeg = 1} of
          SOME rel => evalDiffRelation qCtx (rel, airyY) | NONE => false);
      Expect.that ("ps-diffDep-expX2-NONE",
        PS.diffDep qCtx {series = expX2, order = 1, coeffDeg = 0} = NONE);
      Expect.that ("ps-diffDep-expX2-SOME",
        case PS.diffDep qCtx {series = expX2, order = 1, coeffDeg = 1} of
          SOME rel => evalDiffRelation qCtx (rel, expX2) | NONE => false);
      expectMathError ("ps-diffDep-neg-order", MathError.Domain,
        fn () => PS.diffDep qCtx {series = expX, order = ~1, coeffDeg = 0});
      expectMathError ("ps-diffDep-short-prec", MathError.Precision,
        fn () => PS.diffDep qCtx {series = shortSer, order = 2, coeffDeg = 1});
      expectMathError ("ps-diffDep-posval-prec", MathError.Precision,
        fn () => PS.diffDep qCtx {series = x10Exp, order = 1, coeffDeg = 5})
    end) handle MathError.Error {oper, msg, ...} => Expect.fail ("deps Error: " ^ oper ^ " - " ^ msg)

  fun testPowerSeriesInPolyCtx () =
    let
      val qR = #ring qCtx
      val vfc = PS.valuedFieldCtx qCtx
      val psFld = #field vfc
      val psR = #ring psFld
      val psOne = #one psR

      val s1 = PS.fromCoeffs qR {valuation = 0, coeffs = Vector.fromList [qi 1, qi 1, qi 1, qi 1, qi 1, qi 1]}
      val s2 = PS.fromCoeffs qR {valuation = 1, coeffs = Vector.fromList [qi 2, qi ~1, qi 3, qi 0, qi 0]}

      val lin1 = polyFromList psR [PS.neg qR s1, psOne]
      val lin2 = polyFromList psR [PS.neg qR s2, psOne]
      val p = PC.mul psR (lin1, lin2)
      val dp = PC.deriv psR p
      val mid = #divF psFld (PS.add qR (s1, s2), #fromInt psR 2)
      val evalAtS1 = PC.eval psR (p, s1)
      val evalDpMid = PC.eval psR (dp, mid)
    in
      Expect.eq Int.toString ("ps-polyctx-deg", 2, fn () => PC.degree p);
      Expect.that ("ps-polyctx-eval-root", PS.relPrec evalAtS1 = 0);
      Expect.that ("ps-polyctx-deriv-midpoint", PS.relPrec evalDpMid = 0)
    end

  val tests =
    Test.describe "math/poly/ratfunc_series"
      [Test.it "ratfunc-canonical-arith" testRatFuncCanonicalAndArith,
       Test.it "ratfunc-eval-fieldctx-polyctx" testRatFuncFixesAndFieldCtx,
       Test.it "powerseries-core-laurent-vfc" testPowerSeriesCore,
       Test.it "powerseries-calculus-transforms" testPowerSeriesCalculusAndTransforms,
       Test.it "powerseries-transcendentals" testPowerSeriesTranscendentals,
       Test.it "powerseries-dependencies" testPowerSeriesDependencies,
       Test.it "powerseries-in-polyctx" testPowerSeriesInPolyCtx]
end

structure RatFuncSeriesTestMain =
  Main (struct val name = "math/poly/ratfunc_series" val tests = RatFuncSeriesTest.tests end)
val () = RatFuncSeriesTestMain.main ()
