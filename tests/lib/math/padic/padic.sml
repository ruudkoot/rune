(* libraries: test/unit rational math/algebra math/nt math/poly math/padic *)
(* M12 black-box acceptance tests for lib/math/padic: Padic and PadicPoly. *)

structure PadicTest =
struct
  structure R = Rational
  structure P = Padic
  structure PP = PadicPoly

  fun z (n : int) : IntInf.int = IntInf.fromInt n

  fun q (n : int, d : int) : R.t = R.make (z n, z d)

  fun qz (n : IntInf.int, d : IntInf.int) : R.t = R.make (n, d)

  fun ipow (b : IntInf.int, e : int) : IntInf.int =
    if e <= 0 then z 1
    else if e mod 2 = 0 then
      let val h = ipow (b, e div 2) in IntInf.* (h, h) end
    else IntInf.* (b, ipow (b, e - 1))

  fun mathErrorKindStr (k : MathError.kind) : string =
    case k of
      MathError.Domain => "Domain"
    | MathError.DivByZero => "DivByZero"
    | MathError.Precision => "Precision"
    | MathError.NotPrime => "NotPrime"
    | MathError.Budget => "Budget"
    | _ => "Other"

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    (ignore (f ()); Expect.fail (label ^ ": did not raise"))
    handle MathError.Error {kind, msg, ...} =>
      if kind = expected then Expect.that (label, true)
      else Expect.fail (label ^ ": expected " ^ mathErrorKindStr expected ^
                        ", got " ^ mathErrorKindStr kind ^ " (" ^ msg ^ ")")

  fun pValOfInt (p : IntInf.int, n : IntInf.int) : int =
    if n = z 0 then 1000000
    else
      let
        fun go (x, acc) =
          if IntInf.rem (x, p) = z 0 then go (IntInf.quot (x, p), acc + 1)
          else acc
      in
        go (IntInf.abs n, 0)
      end

  fun pValOfRat (f : P.field, r : R.t) : int =
    let
      val x = P.fromRat (f, r, 1)
    in
      if P.isZero x then 1000000 else P.valuation x
    end

  (* Checks whether a and b agree at least up to absolute p-adic precision targetAbs. *)
  fun padicAgreesTo (f : P.field, a : P.t, b : P.t, targetAbs : int) : bool =
    let
      val d = P.sub (f, a, b)
    in
      P.valuation d >= targetAbs
    end

  (* Evaluates an IntPoly.t at a Padic.t element. *)
  fun evalIntPolyPadic (f : P.field, poly : IntPoly.t, x : P.t, prec : int) : P.t =
    let
      val cs = IntPoly.toCoeffs poly
      val n = Vector.length cs
      fun go (i, acc) =
        if i < 0 then acc
        else
          let
            val ci = Vector.sub (cs, i)
            val cPadic =
              if ci = z 0 then P.zero (f, prec + 10)
              else P.fromInt (f, ci, prec + 10)
          in
            go (i - 1, P.add (f, P.mul (f, acc, x), cPadic))
          end
    in
      go (n - 1, P.zero (f, prec + 10))
    end

  fun padicPolyDeg (p : P.t PolyCtx.poly) : int =
    let
      fun go i =
        if i < 0 then ~1
        else if P.isZero (Vector.sub (p, i)) then go (i - 1)
        else i
    in
      go (Vector.length p - 1)
    end

  fun padicPolyMul (f : P.field, a : P.t PolyCtx.poly, b : P.t PolyCtx.poly, prec : int)
      : P.t PolyCtx.poly =
    let
      val da = Vector.length a - 1
      val db = Vector.length b - 1
    in
      if da < 0 orelse db < 0 then Vector.fromList []
      else
        Vector.tabulate (da + db + 1, fn k =>
          List.foldl
            (fn (i, acc) =>
              let val j = k - i
              in
                if i <= da andalso j >= 0 andalso j <= db then
                  P.add (f, acc, P.mul (f, Vector.sub (a, i), Vector.sub (b, j)))
                else acc
              end)
            (P.zero (f, prec))
            (List.tabulate (k + 1, fn idx => idx)))
    end

  fun padicPolyPow (f : P.field, a : P.t PolyCtx.poly, e : int, prec : int) : P.t PolyCtx.poly =
    if e = 0 then Vector.fromList [P.fromInt (f, z 1, prec)]
    else if e = 1 then a
    else
      let
        val half = padicPolyPow (f, a, e div 2, prec)
        val sq = padicPolyMul (f, half, half, prec)
      in
        if e mod 2 = 0 then sq else padicPolyMul (f, sq, a, prec)
      end

  fun evalPadicPoly (f : P.field, poly : P.t PolyCtx.poly, x : P.t, prec : int) : P.t =
    let
      val n = Vector.length poly
      fun go (i, acc) =
        if i < 0 then acc
        else go (i - 1, P.add (f, P.mul (f, acc, x), Vector.sub (poly, i)))
    in
      go (n - 1, P.zero (f, prec + 10))
    end

  fun mkIntPoly (coeffs : int list) : IntPoly.t =
    IntPoly.fromCoeffs (Vector.fromList (List.map z coeffs))

  (* ---- 1. Padic: Construction, canonical form, truncation & cancellation ---- *)
  fun testPadicConstruction () =
    let
      val f2 = P.makeField (z 2)
      val f3 = P.makeField (z 3)
      val f5 = P.makeField (z 5)
      val f7 = P.makeField (z 7)
      val f257 = P.makeField (z 257)
      val z5 = P.zero (f5, 4)
      val zNeg = P.zero (f5, ~3)
      val zFromInt = P.fromInt (f5, z 0, 6)
      val x75 = P.fromInt (f5, z 75, 4)
      val r3_25 = P.fromRat (f5, q (3, 25), 5)
      val r75_7 = P.fromRat (f5, q (75, 7), 4)
      val r0 = P.fromRat (f5, R.zero, 5)
      val cancel1 = P.fromInt (f5, z (1 + 5 * 2 + 25 * 3 + 125 * 4), 5)
      val cancel2 = P.fromInt (f5, z (1 + 5 * 2 + 25 * 4 + 125 * 1), 5)
      val diffCancel = P.sub (f5, cancel1, cancel2)
      val diffSelf = P.sub (f5, x75, x75)
      val truncX = P.changePrec (f5, x75, 2)
      val extX = P.changePrec (f5, truncX, 5)
      val zeroX = P.changePrec (f5, x75, 0)
    in
      Expect.eq IntInf.toString ("prime-2", z 2, fn () => P.prime f2);
      Expect.eq IntInf.toString ("prime-3", z 3, fn () => P.prime f3);
      Expect.eq IntInf.toString ("prime-5", z 5, fn () => P.prime f5);
      Expect.eq IntInf.toString ("prime-7", z 7, fn () => P.prime f7);
      Expect.eq IntInf.toString ("prime-257", z 257, fn () => P.prime f257);

      Expect.that ("zero-pos", P.isZero z5 andalso P.valuation z5 = 4 andalso P.relPrec z5 = 0);
      Expect.that ("zero-neg", P.isZero zNeg andalso P.valuation zNeg = ~3 andalso P.relPrec zNeg = 0);
      Expect.that ("fromInt-zero", P.isZero zFromInt andalso P.relPrec zFromInt = 0 andalso P.valuation zFromInt = 6);
      Expect.that ("fromRat-zero", P.isZero r0 andalso P.relPrec r0 = 0 andalso P.valuation r0 = 5);

      Expect.that ("fromInt-75-canon",
        not (P.isZero x75) andalso P.valuation x75 = 2 andalso P.relPrec x75 = 4);
      Expect.that ("fromRat-3/25-canon",
        not (P.isZero r3_25) andalso P.valuation r3_25 = ~2 andalso P.relPrec r3_25 = 5);
      Expect.that ("fromRat-75/7-canon",
        not (P.isZero r75_7) andalso P.valuation r75_7 = 2 andalso P.relPrec r75_7 = 4);

      (* Lift roundtrip *)
      Expect.that ("lift-int-roundtrip",
        P.fromRat (f5, P.lift (f5, x75), 4) = x75);
      Expect.that ("lift-rat-negval-roundtrip",
        P.fromRat (f5, P.lift (f5, r3_25), 5) = r3_25);
      Expect.that ("lift-rat-75/7-roundtrip",
        P.fromRat (f5, P.lift (f5, r75_7), 4) = r75_7);
      Expect.that ("lift-zero",
        R.isZero (P.lift (f5, z5)) orelse pValOfRat (f5, P.lift (f5, z5)) >= 4);

      (* changePrec *)
      Expect.that ("changePrec-trunc",
        P.valuation truncX = 2 andalso P.relPrec truncX = 2 andalso
        padicAgreesTo (f5, x75, truncX, 4));
      Expect.that ("changePrec-extend",
        P.valuation extX = 2 andalso P.relPrec extX = 5 andalso
        P.changePrec (f5, extX, 2) = truncX);
      Expect.that ("changePrec-zero",
        P.isZero zeroX andalso P.valuation zeroX = 2 andalso P.relPrec zeroX = 0);

      (* Cancellation precision propagation: x - x = O(p^k) and partial cancellation *)
      Expect.that ("cancel-self-zero",
        P.isZero diffSelf andalso P.relPrec diffSelf = 0 andalso P.valuation diffSelf = 6);
      Expect.that ("cancel-partial-val-and-prec",
        not (P.isZero diffCancel) andalso P.valuation diffCancel = 2 andalso P.relPrec diffCancel = 3);

      (* toString *)
      Expect.that ("toString-nonempty",
        String.size (P.toString (f5, x75)) > 0 andalso
        String.size (P.toString (f5, z5)) > 0 andalso
        P.toString (f5, x75) <> P.toString (f5, z5))
    end

  (* ---- 2. Padic: Arithmetic for p = 2, 3, 5, 7 including negative valuations ---- *)
  fun testPadicArithmeticForPrime (pInt : int) =
    let
      val p = z pInt
      val f = P.makeField p
      val k = 10
      val numA = IntInf.+ (p, z 1)
      val numB = IntInf.+ (IntInf.* (p, z 2), z 1)
      val numC = IntInf.+ (IntInf.* (p, z 3), z 1)
      val denC = IntInf.+ (IntInf.* (p, z 5), z 1)
      val aRat = qz (numA, IntInf.* (p, p))
      val bRat = qz (numB, p)
      val cRat = qz (IntInf.* (numC, p), denC)
      val a = P.fromRat (f, aRat, k)
      val b = P.fromRat (f, bRat, k)
      val c = P.fromRat (f, cRat, k)
      val one = P.fromInt (f, z 1, k)
      val qf = RingCtx.ratFieldCtx
      val qr = #ring qf
      val abExpected = P.fromRat (f, #add qr (aRat, bRat), k)
      val aSubBExpected = P.fromRat (f, #sub qr (aRat, bRat), k)
      val abMulExpected = P.fromRat (f, #mul qr (aRat, bRat), k)
      val aDivBExpected = P.fromRat (f, #divF qf (aRat, bRat), k)
      val aInvExpected = P.fromRat (f, #inv qf aRat, k)
      val lhsDist = P.mul (f, P.add (f, a, b), c)
      val rhsDist = P.add (f, P.mul (f, a, c), P.mul (f, b, c))
      val zeroP = P.zero (f, 3)
      val tag = "arith-p" ^ Int.toString pInt
    in
      Expect.that (tag ^ "-add-negval", padicAgreesTo (f, P.add (f, a, b), abExpected, k - 2));
      Expect.that (tag ^ "-sub-negval", padicAgreesTo (f, P.sub (f, a, b), aSubBExpected, k - 2));
      Expect.that (tag ^ "-neg-cancel",
        P.isZero (P.add (f, a, P.neg (f, a))) andalso
        P.valuation (P.add (f, a, P.neg (f, a))) = P.valuation a + P.relPrec a);
      Expect.that (tag ^ "-mul-negval",
        P.valuation (P.mul (f, a, b)) = P.valuation a + P.valuation b andalso
        padicAgreesTo (f, P.mul (f, a, b), abMulExpected, k - 3));
      Expect.that (tag ^ "-inv-negval",
        P.valuation (P.inv (f, a)) = ~(P.valuation a) andalso
        padicAgreesTo (f, P.inv (f, a), aInvExpected, k + 2) andalso
        padicAgreesTo (f, P.mul (f, a, P.inv (f, a)), one, k));
      Expect.that (tag ^ "-divF-negval",
        padicAgreesTo (f, P.divF (f, a, b), aDivBExpected, k - 1) andalso
        padicAgreesTo (f, P.divF (f, a, b), P.mul (f, a, P.inv (f, b)), k - 1));
      Expect.that (tag ^ "-distrib",
        padicAgreesTo (f, lhsDist, rhsDist, k - 2));
      Expect.that (tag ^ "-pow-0", padicAgreesTo (f, P.pow (f, a, z 0), one, k));
      Expect.that (tag ^ "-pow-pos",
        padicAgreesTo (f, P.pow (f, b, z 5),
          P.mul (f, P.mul (f, b, b), P.mul (f, b, P.mul (f, b, b))), k - 5));
      Expect.that (tag ^ "-pow-neg",
        padicAgreesTo (f, P.pow (f, a, z ~3), P.inv (f, P.pow (f, a, z 3)), k + 6));
      Expect.that (tag ^ "-mul-zero",
        P.isZero (P.mul (f, zeroP, a)) andalso P.valuation (P.mul (f, zeroP, a)) = 3 + P.valuation a);
      expectMathError (tag ^ "-inv-zero", MathError.DivByZero, fn () => P.inv (f, zeroP));
      expectMathError (tag ^ "-div-zero", MathError.DivByZero, fn () => P.divF (f, a, zeroP));
      expectMathError (tag ^ "-pow-zero-neg", MathError.DivByZero, fn () => P.pow (f, zeroP, z ~1))
    end

  fun testPadicArithmetic () =
    List.app testPadicArithmeticForPrime [2, 3, 5, 7]

  (* ---- 3. Padic: Teichmuller, sqrtOpt, sqrtnOpt ---- *)
  fun testTeichmullerAndRoots () =
    let
      val k = 10
      fun checkOddTeich (pInt : int) =
        let
          val p = z pInt
          val f = P.makeField p
          val one = P.fromInt (f, z 1, k)
          val units = List.tabulate (pInt - 1, fn i => i + 1)
          val tag = "teich-p" ^ Int.toString pInt
        in
          List.app (fn aInt =>
            let
              val a = P.fromInt (f, z aInt, k)
              val w = P.teichmuller (f, a)
              val wPow = P.pow (f, w, z (pInt - 1))
              val wPerturbed = P.teichmuller (f, P.fromInt (f, z (aInt + pInt * 2), k))
            in
              Expect.that (tag ^ "-" ^ Int.toString aInt ^ "-root",
                padicAgreesTo (f, wPow, one, k));
              Expect.that (tag ^ "-" ^ Int.toString aInt ^ "-cong",
                P.valuation (P.sub (f, w, a)) >= 1);
              Expect.that (tag ^ "-" ^ Int.toString aInt ^ "-unique",
                padicAgreesTo (f, w, wPerturbed, k))
            end) units
        end
      val f2 = P.makeField (z 2)
      val f3 = P.makeField (z 3)
      val f5 = P.makeField (z 5)
      val f7 = P.makeField (z 7)
      val one2 = P.fromInt (f2, z 1, k)
      val negOne2 = P.fromInt (f2, z ~1, k)
      val w2_1 = P.teichmuller (f2, P.fromInt (f2, z 1, k))
      val w2_3 = P.teichmuller (f2, P.fromInt (f2, z 3, k))
      val w2_5 = P.teichmuller (f2, P.fromInt (f2, z 5, k))
      val w2_7 = P.teichmuller (f2, P.fromInt (f2, z 7, k))

      fun checkSqrtSome (tag : string, f : P.field, a : P.t, expVal : int) =
        case P.sqrtOpt (f, a) of
          NONE => Expect.fail (tag ^ ": expected SOME")
        | SOME s =>
            Expect.that (tag,
              P.valuation s = expVal andalso
              padicAgreesTo (f, P.mul (f, s, s), a, P.valuation a + P.relPrec a - 1))

      fun checkSqrtnSome (tag : string, f : P.field, a : P.t, n : int) =
        case P.sqrtnOpt (f, a, n) of
          NONE => Expect.fail (tag ^ ": expected SOME")
        | SOME r =>
            let
              val checkPrec =
                if P.valuation a >= 0 then k - 2 else P.valuation a + k - 2
            in
              Expect.that (tag,
                padicAgreesTo (f, P.pow (f, r, z n), a, checkPrec))
            end
    in
      List.app checkOddTeich [3, 5, 7];
      (* p = 2 Teichmuller: w^2 = 1 and w = a mod 4 (hence mod 2) *)
      Expect.that ("teich-p2-sq",
        padicAgreesTo (f2, P.pow (f2, w2_1, z 2), one2, k) andalso
        padicAgreesTo (f2, P.pow (f2, w2_3, z 2), one2, k) andalso
        padicAgreesTo (f2, P.pow (f2, w2_5, z 2), one2, k) andalso
        padicAgreesTo (f2, P.pow (f2, w2_7, z 2), one2, k));
      Expect.that ("teich-p2-signs",
        padicAgreesTo (f2, w2_1, one2, k) andalso
        padicAgreesTo (f2, w2_5, one2, k) andalso
        padicAgreesTo (f2, w2_3, negOne2, k) andalso
        padicAgreesTo (f2, w2_7, negOne2, k));

      (* sqrtOpt: odd primes *)
      checkSqrtSome ("sqrt-p3-1", f3, P.fromInt (f3, z 1, k), 0);
      checkSqrtSome ("sqrt-p3-negVal", f3, P.fromRat (f3, q (7, 9), k), ~1);
      Expect.that ("sqrt-p3-nonsq-2", P.sqrtOpt (f3, P.fromInt (f3, z 2, k)) = NONE);
      Expect.that ("sqrt-p3-oddval", P.sqrtOpt (f3, P.fromInt (f3, z 3, k)) = NONE);

      checkSqrtSome ("sqrt-p5-4", f5, P.fromInt (f5, z 4, k), 0);
      checkSqrtSome ("sqrt-p5-neg1", f5, P.fromInt (f5, z ~1, k), 0);
      checkSqrtSome ("sqrt-p5-25x11", f5, P.fromInt (f5, z (25 * 11), k), 1);
      Expect.that ("sqrt-p5-nonsq-2", P.sqrtOpt (f5, P.fromInt (f5, z 2, k)) = NONE);
      Expect.that ("sqrt-p5-oddval", P.sqrtOpt (f5, P.fromInt (f5, z 5, k)) = NONE);

      checkSqrtSome ("sqrt-p7-2", f7, P.fromInt (f7, z 2, k), 0);
      Expect.that ("sqrt-p7-nonsq-3", P.sqrtOpt (f7, P.fromInt (f7, z 3, k)) = NONE);

      (* sqrtOpt: p = 2 mod 8 rules *)
      checkSqrtSome ("sqrt-p2-17", f2, P.fromInt (f2, z 17, k), 0);
      checkSqrtSome ("sqrt-p2-9", f2, P.fromInt (f2, z 9, k), 0);
      checkSqrtSome ("sqrt-p2-4x17", f2, P.fromInt (f2, z (4 * 17), k), 1);
      checkSqrtSome ("sqrt-p2-9/16", f2, P.fromRat (f2, q (9, 16), k), ~2);
      Expect.that ("sqrt-p2-3-mod8", P.sqrtOpt (f2, P.fromInt (f2, z 3, k)) = NONE);
      Expect.that ("sqrt-p2-5-mod8", P.sqrtOpt (f2, P.fromInt (f2, z 5, k)) = NONE);
      Expect.that ("sqrt-p2-7-mod8", P.sqrtOpt (f2, P.fromInt (f2, z 7, k)) = NONE);
      Expect.that ("sqrt-p2-oddval", P.sqrtOpt (f2, P.fromInt (f2, z 2, k)) = NONE);
      Expect.that ("sqrt-p2-zero",
        case P.sqrtOpt (f2, P.zero (f2, 6)) of
          SOME zrt => P.isZero zrt andalso P.valuation zrt >= 3
        | NONE => false);

      (* sqrtnOpt including p | n and negative n *)
      checkSqrtnSome ("sqrtn-p5-cube-2", f5, P.fromInt (f5, z 2, k), 3);
      checkSqrtnSome ("sqrtn-p5-cube-250", f5, P.fromInt (f5, z 250, k), 3);
      checkSqrtnSome ("sqrtn-p5-neg3", f5, P.fromInt (f5, z 3, k), ~3);
      Expect.that ("sqrtn-p5-cube-badval", P.sqrtnOpt (f5, P.fromInt (f5, z 25, k), 3) = NONE);
      checkSqrtnSome ("sqrtn-p7-cube-8", f7, P.fromInt (f7, z 8, k), 3);
      Expect.that ("sqrtn-p7-cube-2-NONE", P.sqrtnOpt (f7, P.fromInt (f7, z 2, k), 3) = NONE);

      (* p | n cases *)
      Expect.that ("sqrtn-p5-5th-1+5-NONE", P.sqrtnOpt (f5, P.fromInt (f5, z 6, k), 5) = NONE);
      checkSqrtnSome ("sqrtn-p5-5th-1+25", f5, P.fromInt (f5, z 26, k), 5);
      Expect.that ("sqrtn-p3-3rd-1+3-NONE", P.sqrtnOpt (f3, P.fromInt (f3, z 4, k), 3) = NONE);
      checkSqrtnSome ("sqrtn-p3-3rd-1+9", f3, P.fromInt (f3, z 10, k), 3);
      Expect.that ("sqrtn-p2-4th-9-NONE", P.sqrtnOpt (f2, P.fromInt (f2, z 9, k), 4) = NONE);
      checkSqrtnSome ("sqrtn-p2-4th-17", f2, P.fromInt (f2, z 17, k), 4);
      Expect.that ("sqrtn-p5-zero-negval-ceil",
        case P.sqrtnOpt (f5, P.zero (f5, ~3), 4) of
          SOME zrt => P.isZero zrt andalso P.valuation zrt = 0
        | NONE => false);
      expectMathError ("sqrtn-n0", MathError.Domain, fn () => P.sqrtnOpt (f5, P.fromInt (f5, z 1, k), 0))
    end

  (* ---- 4. Padic: exp, log, gamma, lnGamma, valuedFieldCtx ---- *)
  fun testTranscendental () =
    let
      val k = 10
      fun checkExpLogOdd (pInt : int) =
        let
          val p = z pInt
          val f = P.makeField p
          val tag = "explog-p" ^ Int.toString pInt
          val px1 = P.fromInt (f, IntInf.* (p, z 2), k)
          val px2 = P.fromInt (f, IntInf.* (p, z 3), k)
          val onePlusPx = P.add (f, P.fromInt (f, z 1, k), px1)
          val u1 = P.fromInt (f, z 2, k)
          val u2 = P.fromRat (f, q (3, 7), k)
          val xProd = P.mul (f, u1, u2)
          val pElem = P.fromInt (f, p, k)
          val teich2 = P.teichmuller (f, u1)
        in
          Expect.that (tag ^ "-exp0", padicAgreesTo (f, P.exp (f, P.zero (f, k)), P.fromInt (f, z 1, k), k));
          Expect.that (tag ^ "-log1", P.isZero (P.log (f, P.fromInt (f, z 1, k))));
          Expect.that (tag ^ "-logp=0", P.isZero (P.log (f, pElem)));
          Expect.that (tag ^ "-log-teich=0", P.valuation (P.log (f, teich2)) >= k - 1);
          Expect.that (tag ^ "-exp-log",
            padicAgreesTo (f, P.exp (f, P.log (f, onePlusPx)), onePlusPx, k - 2));
          Expect.that (tag ^ "-log-exp",
            padicAgreesTo (f, P.log (f, P.exp (f, px1)), px1, k - 2));
          Expect.that (tag ^ "-exp-hom",
            padicAgreesTo (f, P.exp (f, P.add (f, px1, px2)),
              P.mul (f, P.exp (f, px1), P.exp (f, px2)), k - 2));
          Expect.that (tag ^ "-log-hom",
            padicAgreesTo (f, P.log (f, xProd), P.add (f, P.log (f, u1), P.log (f, u2)), k - 2));
          Expect.that (tag ^ "-log-hom-with-p",
            padicAgreesTo (f, P.log (f, P.mul (f, pElem, u1)), P.log (f, u1), k - 2));
          expectMathError (tag ^ "-exp-disk-unit", MathError.Domain, fn () => P.exp (f, u1));
          expectMathError (tag ^ "-log-zero", MathError.Domain, fn () => P.log (f, P.zero (f, k)))
        end
      val f2 = P.makeField (z 2)
      val f3 = P.makeField (z 3)
      val f5 = P.makeField (z 5)
      val f7 = P.makeField (z 7)
      val f257 = P.makeField (z 257)
      val four = P.fromInt (f2, z 4, 12)
      val eight = P.fromInt (f2, z 8, 12)
      val onePlus4 = P.fromInt (f2, z 5, 12)
      val u2_3 = P.fromInt (f2, z 3, 12)
      val u2_5 = P.fromInt (f2, z 5, 12)

      (* Morita Gamma helpers *)
      fun moritaInt (p : IntInf.int, n : int) : IntInf.int =
        let
          fun prod (i, acc) =
            if i >= n then acc
            else if IntInf.rem (z i, p) = z 0 then prod (i + 1, acc)
            else prod (i + 1, IntInf.* (acc, z i))
          val sgn = if n mod 2 = 0 then z 1 else z ~1
        in
          IntInf.* (sgn, prod (1, z 1))
        end

      fun checkGammaForPrime (pInt : int, prec : int) =
        let
          val p = z pInt
          val f = P.makeField p
          val tag = "gamma-p" ^ Int.toString pInt
          val one = P.fromInt (f, z 1, prec)
          val xUnit = P.fromRat (f, qz (IntInf.+ (p, z 1), IntInf.+ (IntInf.* (p, z 2), z 1)), prec)
          val xDivP = P.fromRat (f, qz (IntInf.* (p, IntInf.+ (p, z 1)), IntInf.+ (IntInf.* (p, z 3), z 1)), prec)
          val negVal = P.fromRat (f, qz (z 1, p), prec)
          val intsToCheck = [0, 1, 2, 3, 4, 5, 6, 7]
        in
          Expect.that (tag ^ "-0", padicAgreesTo (f, P.gamma (f, P.zero (f, prec)), one, prec - 1));
          List.app (fn n =>
            if n = 0 then ()
            else
              let
                val gn = P.gamma (f, P.fromInt (f, z n, prec))
                val expN = P.fromInt (f, moritaInt (p, n), prec)
              in
                Expect.that (tag ^ "-int-" ^ Int.toString n,
                  padicAgreesTo (f, gn, expN, prec - 1))
              end) intsToCheck;
          (* Functional equation: Gamma_p(x + 1) = -x * Gamma_p(x) if v_p(x) = 0, else -Gamma_p(x) *)
          Expect.that (tag ^ "-funceq-unit",
            padicAgreesTo (f,
              P.gamma (f, P.add (f, xUnit, one)),
              P.neg (f, P.mul (f, xUnit, P.gamma (f, xUnit))),
              prec - 2));
          Expect.that (tag ^ "-funceq-divp",
            padicAgreesTo (f,
              P.gamma (f, P.add (f, xDivP, one)),
              P.neg (f, P.gamma (f, xDivP)),
              prec - 2));
          (* Domain error outside Z_p *)
          expectMathError (tag ^ "-domain-negval", MathError.Domain, fn () => P.gamma (f, negVal))
        end

      (* Diamond lnGamma on Z_p and Q_p \ Z_p *)
      fun checkLnGamma (pInt : int, prec : int) =
        let
          val p = z pInt
          val f = P.makeField p
          val tag = "lngamma-p" ^ Int.toString pInt
          val one = P.fromInt (f, z 1, prec)
          val xZp = P.fromRat (f, qz (IntInf.+ (p, z 1), IntInf.+ (IntInf.* (p, z 2), z 1)), prec)
          val xOutZp = P.fromRat (f, qz (IntInf.+ (p, z 1), p), prec)
          val xOutZp2 = P.fromRat (f, qz (IntInf.+ (p, z 1), IntInf.* (p, p)), prec)
        in
          Expect.that (tag ^ "-matches-log-gamma-Zp",
            padicAgreesTo (f, P.lnGamma (f, xZp), P.log (f, P.gamma (f, xZp)), prec - 2));
          Expect.that (tag ^ "-diff-outZp-1",
            padicAgreesTo (f,
              P.sub (f, P.lnGamma (f, P.add (f, xOutZp, one)), P.lnGamma (f, xOutZp)),
              P.log (f, xOutZp),
              prec - 3));
          Expect.that (tag ^ "-diff-outZp-2",
            padicAgreesTo (f,
              P.sub (f, P.lnGamma (f, P.add (f, xOutZp2, one)), P.lnGamma (f, xOutZp2)),
              P.log (f, xOutZp2),
              prec - 3));
          Expect.that (tag ^ "-antisym-outZp",
            P.valuation (P.add (f, P.lnGamma (f, xOutZp), P.lnGamma (f, P.sub (f, one, xOutZp))))
            >= prec - 3)
        end
    in
      List.app (fn p =>
        checkExpLogOdd p
        handle MathError.Error {kind, oper, msg} =>
          Expect.fail ("explog-p" ^ Int.toString p ^ " raised " ^ mathErrorKindStr kind ^
                       " in " ^ oper ^ ": " ^ msg)) [3, 5, 7];
      (* p = 2 exp/log boundary: v_2(x) > 1 means >= 2 *)
      Expect.that ("explog-p2-exp-log",
        padicAgreesTo (f2, P.exp (f2, P.log (f2, onePlus4)), onePlus4, 8));
      Expect.that ("explog-p2-log-exp",
        padicAgreesTo (f2, P.log (f2, P.exp (f2, four)), four, 8));
      Expect.that ("explog-p2-exp-hom",
        padicAgreesTo (f2, P.exp (f2, P.add (f2, four, eight)),
          P.mul (f2, P.exp (f2, four), P.exp (f2, eight)), 8));
      Expect.that ("explog-p2-log-hom",
        padicAgreesTo (f2, P.log (f2, P.mul (f2, u2_3, u2_5)),
          P.add (f2, P.log (f2, u2_3), P.log (f2, u2_5)), 8));
      expectMathError ("explog-p2-exp-v1-domain", MathError.Domain,
        fn () => P.exp (f2, P.fromInt (f2, z 2, 10)));
      expectMathError ("explog-p2-exp-v0-domain", MathError.Domain,
        fn () => P.exp (f2, u2_3));

      (* Morita Gamma for small p <= 250 and larger p = 257 *)
      List.app (fn (p, pr) =>
        checkGammaForPrime (p, pr)
        handle MathError.Error {kind, oper, msg} =>
          Expect.fail ("gamma-p" ^ Int.toString p ^ " raised " ^ mathErrorKindStr kind ^
                       " in " ^ oper ^ ": " ^ msg))
        [(2, 10), (3, 10), (5, 10), (7, 10), (257, 6)];
      (Expect.that ("gamma-p257-256",
        padicAgreesTo (f257,
          P.gamma (f257, P.fromInt (f257, z 256, 6)),
          P.fromInt (f257, moritaInt (z 257, 256), 6), 5))
       handle MathError.Error {kind, oper, msg} =>
         Expect.fail ("gamma-p257-256 raised " ^ mathErrorKindStr kind ^ " in " ^ oper ^ ": " ^ msg));
      (Expect.that ("gamma-p257-257",
        padicAgreesTo (f257,
          P.gamma (f257, P.fromInt (f257, z 257, 6)),
          P.fromInt (f257, moritaInt (z 257, 257), 6), 5))
       handle MathError.Error {kind, oper, msg} =>
         Expect.fail ("gamma-p257-257 raised " ^ mathErrorKindStr kind ^ " in " ^ oper ^ ": " ^ msg));
      (* Gate 2 regressions: Gamma_3(3/2) prec 20, Gamma_5(7/2) prec 30 vs 34, Gamma_257(514) *)
      (let
         val g3Half = P.gamma (f3, P.fromRat (f3, q (1, 2), 20))
         val g3ThreeHalf = P.gamma (f3, P.fromRat (f3, q (3, 2), 20))
         val twoG = P.mul (f3, P.fromInt (f3, z 2, 20), g3ThreeHalf)
         val sqErr = P.sub (f3, P.mul (f3, twoG, twoG), P.fromInt (f3, z 1, 20))
         val relErr = P.sub (f3, g3ThreeHalf, P.neg (f3, P.mul (f3, P.fromRat (f3, q (1, 2), 20), g3Half)))
       in
         Expect.that ("gamma-p3-3/2-sq-prec20", P.valuation sqErr >= 20);
         Expect.that ("gamma-p3-3/2-funceq-prec20", P.valuation relErr >= 20)
       end
       handle MathError.Error {kind, oper, msg} =>
         Expect.fail ("gamma-p3-3/2 raised " ^ mathErrorKindStr kind ^ " in " ^ oper ^ ": " ^ msg));
      (let
         val g5_30 = P.gamma (f5, P.fromRat (f5, q (7, 2), 30))
         val g5_34 = P.gamma (f5, P.fromRat (f5, q (7, 2), 34))
       in
         Expect.that ("gamma-p5-7/2-prec30-vs-34", P.valuation (P.sub (f5, g5_30, g5_34)) >= 30)
       end
       handle MathError.Error {kind, oper, msg} =>
         Expect.fail ("gamma-p5-7/2 raised " ^ mathErrorKindStr kind ^ " in " ^ oper ^ ": " ^ msg));
      (let
         val g257_514 = P.gamma (f257, P.fromInt (f257, z 514, 5))
         val exp257_514 = P.fromInt (f257, moritaInt (z 257, 514), 5)
       in
         Expect.that ("gamma-p257-514", P.valuation (P.sub (f257, g257_514, exp257_514)) >= 5)
       end
       handle MathError.Error {kind, oper, msg} =>
         Expect.fail ("gamma-p257-514 raised " ^ mathErrorKindStr kind ^ " in " ^ oper ^ ": " ^ msg));

      (* Diamond lnGamma *)
      List.app (fn (p, pr) =>
        checkLnGamma (p, pr)
        handle MathError.Error {kind, oper, msg} =>
          Expect.fail ("lngamma-p" ^ Int.toString p ^ " raised " ^ mathErrorKindStr kind ^
                       " in " ^ oper ^ ": " ^ msg))
        [(3, 10), (5, 10), (7, 10), (2, 12)];

      (* valuedFieldCtx *)
      let
        val vf = P.valuedFieldCtx (f5, 8)
        val _ = vf
      in
        Expect.that ("valuedFieldCtx-constructed", true);
        expectMathError ("valuedFieldCtx-prec0", MathError.Precision, fn () => P.valuedFieldCtx (f5, 0));
        expectMathError ("valuedFieldCtx-prec-neg", MathError.Precision, fn () => P.valuedFieldCtx (f5, ~2))
      end;

      (* Ignore unused warnings *)
      ignore f3; ignore f5; ignore f7
    end

  (* ---- 5. PadicPoly: newtonPoly, rootsPadic, padicAppr ---- *)
  fun testNewtonAndRoots () =
    let
      val f2 = P.makeField (z 2)
      val f3 = P.makeField (z 3)
      val f5 = P.makeField (z 5)
      val f7 = P.makeField (z 7)

      (* (x - 5)(x - 25) = x^2 - 30x + 125 at p = 5: root valuations 1 and 2 *)
      val p1 = mkIntPoly [125, ~30, 1]
      val np1 = PP.newtonPoly (p1, z 5)
      (* (x^2 - 5)(x - 1) = x^3 - x^2 - 5x + 5 at p = 5: root valuations 0 and 1/2 (twice) *)
      val p2 = mkIntPoly [5, ~5, ~1, 1]
      val np2 = PP.newtonPoly (p2, z 5)
      (* 25x^2 - 30x + 1 = (5x - 1)? No, (25x - 5)... 125x^2 - 40x + 3 = (5x - 1)(25x - 3) *)
      val pNeg = mkIntPoly [3, ~40, 125]
      val npNeg = PP.newtonPoly (pNeg, z 5)

      fun sortRats (xs : R.t list) : R.t list =
        let
          fun cmpR (a, b) = #compare (#ring RingCtx.ratFieldCtx) (a, b)
          fun insert x [] = [x]
            | insert x (y :: ys) = if cmpR (x, y) <> GREATER then x :: y :: ys else y :: insert x ys
        in
          List.foldl (fn (x, acc) => insert x acc) [] xs
        end

      fun checkRoots (tag : string, f : P.field, poly : IntPoly.t, expectedCount : int, prec : int) =
        let
          val rs = PP.rootsPadic (f, poly, prec)
          val msg = String.concatWith "; " (List.map (fn r => P.toString (f, r)) rs)
        in
          if List.length rs = expectedCount then
            Expect.that (tag ^ "-count", true)
          else
            Expect.fail (tag ^ "-count: expected " ^ Int.toString expectedCount ^
                         ", got " ^ Int.toString (List.length rs) ^ " [" ^ msg ^ "]");
          List.app (fn r =>
            let
              val ev = evalIntPolyPadic (f, poly, r, prec)
            in
              Expect.that (tag ^ "-eval-zero", P.valuation ev >= prec - 2)
            end) rs
        end
    in
      (* Newton polygon slopes *)
      Expect.eq Int.toString ("newton-p1-len", 2, fn () => List.length np1);
      Expect.that ("newton-p1-vals-sum",
        let
          val s = List.foldl (fn (x, acc) => #add (#ring RingCtx.ratFieldCtx) (x, acc)) R.zero np1
        in
          s = R.fromInt ~3 orelse s = R.fromInt 3
        end);
      Expect.that ("newton-p1-slopes",
        let val s = sortRats np1
        in s = [R.fromInt ~2, R.fromInt ~1] orelse s = [R.fromInt 1, R.fromInt 2]
        end);
      Expect.eq Int.toString ("newton-p2-len", 3, fn () => List.length np2);
      Expect.that ("newton-p2-slopes",
        let val s = sortRats np2
        in s = [q (~1, 2), q (~1, 2), R.zero] orelse s = [R.zero, q (1, 2), q (1, 2)]
        end);
      Expect.eq Int.toString ("newton-pNeg-len", 2, fn () => List.length npNeg);
      Expect.that ("newton-pNeg-slopes",
        let val s = sortRats npNeg
        in s = [R.fromInt 1, R.fromInt 2] orelse s = [R.fromInt ~2, R.fromInt ~1]
        end);

      (* rootsPadic *)
      checkRoots ("roots-p5-linear3", f5, mkIntPoly [~6, 11, ~6, 1], 3, 10);
      checkRoots ("roots-p5-clustered", f5, mkIntPoly [168, ~26, 1], 2, 10); (* (x-12)(x-14) mod 5: 2,4; try (x-2)(x-7)(x-12) *)
      checkRoots ("roots-p5-mod5-cluster", f5, mkIntPoly [~168, 122, ~21, 1], 3, 10);
      checkRoots ("roots-p5-negval", f5, pNeg, 2, 10);
      checkRoots ("roots-p5-x2+1", f5, mkIntPoly [1, 0, 1], 2, 12);
      checkRoots ("roots-p3-x2+1-none", f3, mkIntPoly [1, 0, 1], 0, 10);
      checkRoots ("roots-p7-x2-2", f7, mkIntPoly [~2, 0, 1], 2, 10);
      checkRoots ("roots-p2-x2+7", f2, mkIntPoly [7, 0, 1], 2, 12);
      checkRoots ("roots-p2-x2-17", f2, mkIntPoly [~17, 0, 1], 2, 12);
      checkRoots ("roots-p2-x2-5-none", f2, mkIntPoly [~5, 0, 1], 0, 10);
      (* Repeated/clustered roots: (x - 1)(x - 1 - 125) = x^2 - 127x + 126 *)
      checkRoots ("roots-p5-close-cluster", f5, mkIntPoly [126, ~127, 1], 2, 12);
      (* (x - 1)^2 = x^2 - 2x + 1 over Q_5: 1 unique root *)
      checkRoots ("roots-p5-x-1-sq", f5, mkIntPoly [1, ~2, 1], 1, 10);
      (* (5x - 1)^2 = 25x^2 - 10x + 1 over Q_5: 1 root of valuation -1 *)
      let
        val p5x1Sq = mkIntPoly [1, ~10, 25]
        val rNonMonicSq = PP.rootsPadic (f5, p5x1Sq, 10)
      in
        Expect.eq Int.toString ("roots-p5-5x-1-sq-count", 1, fn () => List.length rNonMonicSq);
        Expect.that ("roots-p5-5x-1-sq-val-eval",
          case rNonMonicSq of
            [r] => P.valuation r = ~1 andalso
                   P.valuation (evalIntPolyPadic (f5, p5x1Sq, r, 10)) >= 8
          | _ => false)
      end;
      (* (x - 3)^2 * (x - 2) = x^3 - 8x^2 + 21x - 18 *)
      let
        val rRep = PP.rootsPadic (f5, mkIntPoly [~18, 21, ~8, 1], 10)
      in
        Expect.that ("roots-p5-repeated-nonempty", not (List.null rRep));
        List.app (fn r =>
          Expect.that ("roots-p5-repeated-eval",
            P.valuation (evalIntPolyPadic (f5, mkIntPoly [~18, 21, ~8, 1], r, 10)) >= 8)) rRep
      end;

      (* padicAppr *)
      let
        val pX2p1 = mkIntPoly [1, 0, 1]
        val appr5 = PP.padicAppr (f5, pX2p1, P.fromInt (f5, z 2, 1), 12)
        val appr5Other = PP.padicAppr (f5, pX2p1, P.fromInt (f5, z 3, 1), 12)
        val appr2 = PP.padicAppr (f2, mkIntPoly [~17, 0, 1], P.fromInt (f2, z 1, 3), 12)
        val apprNone = PP.padicAppr (f3, pX2p1, P.fromInt (f3, z 1, 1), 10)
      in
        Expect.eq Int.toString ("padicAppr-p5-2-len", 1, fn () => List.length appr5);
        Expect.that ("padicAppr-p5-2-val",
          let val r = hd appr5
          in
            P.relPrec r >= 12 andalso
            P.valuation (P.sub (f5, r, P.fromInt (f5, z 2, 12))) >= 1 andalso
            P.valuation (evalIntPolyPadic (f5, pX2p1, r, 12)) >= 11
          end);
        Expect.eq Int.toString ("padicAppr-p5-3-len", 1, fn () => List.length appr5Other);
        Expect.that ("padicAppr-p5-distinct",
          not (padicAgreesTo (f5, hd appr5, hd appr5Other, 1)));
        Expect.that ("padicAppr-p2-17",
          not (List.null appr2) andalso
          List.all (fn r => P.valuation (evalIntPolyPadic (f2, mkIntPoly [~17, 0, 1], r, 12)) >= 10) appr2);
        Expect.eq Int.toString ("padicAppr-p3-none", 0, fn () => List.length apprNone)
      end
    end

  (* ---- 6. PadicPoly: factorPadic ---- *)
  fun checkFactorCase (tag : string, f : P.field, poly : IntPoly.t, prec : int, expNumFactors : int option) =
    let
      val facs = PP.factorPadic (f, poly, prec)
      val cs = IntPoly.toCoeffs poly
      val origDeg = IntPoly.degree poly
      val leadOrig = P.fromInt (f, Vector.sub (cs, origDeg), prec + 4)
      val totalDeg =
        List.foldl (fn ((fp, mult), acc) => acc + mult * padicPolyDeg fp) 0 facs
      val prod =
        List.foldl (fn ((fp, mult), acc) =>
          padicPolyMul (f, acc, padicPolyPow (f, fp, mult, prec + 4), prec + 4))
          (Vector.fromList [P.fromInt (f, z 1, prec + 4)])
          facs
      val prodDeg = padicPolyDeg prod
      val prodLead = Vector.sub (prod, prodDeg)
      val scale = P.divF (f, leadOrig, prodLead)
      val prodScaled = Vector.map (fn c => P.mul (f, c, scale)) prod
      val okCoeffs =
        prodDeg = origDeg andalso
        List.all (fn i =>
          let
            val origC =
              if Vector.sub (cs, i) = z 0 then P.zero (f, prec)
              else P.fromInt (f, Vector.sub (cs, i), prec)
            val facC =
              if i < Vector.length prodScaled then Vector.sub (prodScaled, i)
              else P.zero (f, prec)
            val minVal = Int.min (P.valuation origC, 0) + prec - 2
          in
            P.valuation (P.sub (f, origC, facC)) >= minVal
          end)
          (List.tabulate (origDeg + 1, fn i => i))
    in
      (case expNumFactors of
         NONE => ()
       | SOME nf => Expect.eq Int.toString (tag ^ "-numFactors", nf, fn () => List.length facs));
      Expect.eq Int.toString (tag ^ "-degSum", origDeg, fn () => totalDeg);
      Expect.that (tag ^ "-all-pos-mult-deg",
        List.all (fn (fp, mult) => mult >= 1 andalso padicPolyDeg fp >= 1) facs);
      Expect.that (tag ^ "-prod-matches-mod-p^prec", okCoeffs)
    end

  fun testFactorSplitUnram () =
    let
      val f2 = P.makeField (z 2)
      val f3 = P.makeField (z 3)
      val f5 = P.makeField (z 5)
    in
      checkFactorCase ("fac-p5-split", f5, mkIntPoly [18, ~15, ~4, 1], 8, SOME 3);
      checkFactorCase ("fac-p3-irred-x2+1", f3, mkIntPoly [1, 0, 1], 8, SOME 1);
      checkFactorCase ("fac-p2-unram-deg4", f2, mkIntPoly [1, 1, 0, 0, 1], 8, SOME 1);
      checkFactorCase ("fac-p3-f2-lin", f3, mkIntPoly [~1, 1, ~1, 1], 8, SOME 2)
    end

  fun testFactorRamWild () =
    let
      val f2 = P.makeField (z 2)
      val f5 = P.makeField (z 5)
    in
      checkFactorCase ("fac-p5-eisenstein-3", f5, mkIntPoly [~5, 0, 0, 1], 8, SOME 1);
      checkFactorCase ("fac-p5-two-ram-quads", f5, mkIntPoly [50, 0, ~15, 0, 1], 8, SOME 2);
      checkFactorCase ("fac-p2-wild-x2-2", f2, mkIntPoly [~2, 0, 1], 10, SOME 1);
      checkFactorCase ("fac-p2-wild-x2+2x+2", f2, mkIntPoly [2, 2, 1], 10, SOME 1);
      checkFactorCase ("fac-p2-wild-x4+4x2+2", f2, mkIntPoly [2, 0, 4, 0, 1], 10, SOME 1);
      checkFactorCase ("fac-p2-wild-prod", f2, mkIntPoly [2, 4, 5, 3, 1], 10, SOME 2)
    end

  fun testFactorNonMonic () =
    let
      val f2 = P.makeField (z 2)
      val f3 = P.makeField (z 3)
      val f5 = P.makeField (z 5)
    in
      checkFactorCase ("fac-p5-nonmonic", f5, mkIntPoly [1, 6, 5], 8, SOME 2);
      checkFactorCase ("fac-p5-nonmonic-p2", f5, mkIntPoly [3, ~40, 125], 8, SOME 2);
      checkFactorCase ("fac-p2-nonmonic-2x4", f2, mkIntPoly [1, 3, 5, 4, 2], 10, NONE);
      checkFactorCase ("fac-p3-nonmonic-3x3", f3, mkIntPoly [1, 3, 1, 3], 8, SOME 2)
    end

  fun testFactorRepeated () =
    let
      val f2 = P.makeField (z 2)
      val f5 = P.makeField (z 5)
      val pMonicSq = mkIntPoly [1, ~2, 1]
      val pNonMonicSq = mkIntPoly [1, ~10, 25]
      val pNonMonicCube = mkIntPoly [~1, 6, ~12, 8]
      val facsMonic = PP.factorPadic (f5, pMonicSq, 8)
      val facsNonMonicSq = PP.factorPadic (f5, pNonMonicSq, 8)
      val facsNonMonicCube = PP.factorPadic (f2, pNonMonicCube, 10)
    in
      checkFactorCase ("fac-p5-repeated-monic", f5, pMonicSq, 8, SOME 1);
      Expect.that ("fac-p5-repeated-monic-mult2",
        case facsMonic of [(_, m)] => m = 2 | _ => false);
      checkFactorCase ("fac-p5-repeated-nonmonic", f5, pNonMonicSq, 8, SOME 1);
      Expect.that ("fac-p5-repeated-nonmonic-mult2",
        case facsNonMonicSq of [(_, m)] => m = 2 | _ => false);
      checkFactorCase ("fac-p2-repeated-nonmonic-cube", f2, pNonMonicCube, 10, SOME 1);
      Expect.that ("fac-p2-repeated-nonmonic-cube-mult3",
        case facsNonMonicCube of [(_, m)] => m = 3 | _ => false)
    end

  (* ---- 7. PadicPoly: polTeichmuller and padicFields ---- *)
  fun testTeichPolyAndFields () =
    let
      (* Compute x^m mod (P(x), p^prec) where P is monic of degree d *)
      fun polyModReduce (coeffs : IntInf.int array, pPoly : IntInf.int vector, d : int, m : IntInf.int) =
        let
          val degA = Array.length coeffs - 1
          fun go k =
            if k < d then ()
            else
              let val ck = Array.sub (coeffs, k)
              in
                if ck = z 0 then go (k - 1)
                else
                  let
                    val shift = k - d
                    fun subLoop j =
                      if j > d then ()
                      else
                        let
                          val cur = Array.sub (coeffs, shift + j)
                          val pj = Vector.sub (pPoly, j)
                        in
                          Array.update (coeffs, shift + j,
                            IntInf.mod (IntInf.- (cur, IntInf.* (ck, pj)), m));
                          subLoop (j + 1)
                        end
                  in
                    subLoop 0;
                    go (k - 1)
                  end
              end
          val () = go degA
        in
          Vector.tabulate (d, fn i => IntInf.mod (Array.sub (coeffs, i), m))
        end

      fun polyMulMod (a : IntInf.int vector, b : IntInf.int vector, pPoly : IntInf.int vector,
                      d : int, m : IntInf.int) : IntInf.int vector =
        let
          val arr = Array.array (2 * d, z 0)
          fun loopI i =
            if i >= d then ()
            else
              let
                val ai = Vector.sub (a, i)
                fun loopJ j =
                  if j >= d then ()
                  else
                    let val cur = Array.sub (arr, i + j)
                    in
                      Array.update (arr, i + j,
                        IntInf.mod (IntInf.+ (cur, IntInf.* (ai, Vector.sub (b, j))), m));
                      loopJ (j + 1)
                    end
              in
                loopJ 0;
                loopI (i + 1)
              end
        in
          loopI 0;
          polyModReduce (arr, pPoly, d, m)
        end

      fun polyXPowMod (exp : IntInf.int, pPoly : IntInf.int vector, d : int, m : IntInf.int)
          : IntInf.int vector =
        let
          val oneVec = Vector.tabulate (d, fn i => if i = 0 then z 1 else z 0)
          val xVec =
            if d = 1 then
              Vector.fromList [IntInf.mod (IntInf.~ (Vector.sub (pPoly, 0)), m)]
            else
              Vector.tabulate (d, fn i => if i = 1 then z 1 else z 0)
          fun go (e, base, acc) =
            if e = z 0 then acc
            else
              let
                val nextAcc =
                  if IntInf.rem (e, z 2) = z 1 then polyMulMod (acc, base, pPoly, d, m)
                  else acc
                val nextBase = polyMulMod (base, base, pPoly, d, m)
              in
                go (IntInf.quot (e, z 2), nextBase, nextAcc)
              end
        in
          go (exp, xVec, oneVec)
        end

      fun checkPolTeich (pInt : int, deg : int, prec : int) =
        let
          val p = z pInt
          val f = P.makeField p
          val poly = PP.polTeichmuller (p, deg, prec)
          val cs = IntPoly.toCoeffs poly
          val m = ipow (p, prec)
          val exp = IntInf.- (ipow (p, deg), z 1)
          val rem = polyXPowMod (exp, cs, deg, m)
          val oneVec = Vector.tabulate (deg, fn i => if i = 0 then z 1 else z 0)
          val facs = PP.factorPadic (f, poly, prec)
          val tag = "polTeich-p" ^ Int.toString pInt ^ "-d" ^ Int.toString deg
        in
          Expect.eq Int.toString (tag ^ "-deg", deg, fn () => IntPoly.degree poly);
          Expect.eq IntInf.toString (tag ^ "-monic", z 1, fn () => Vector.sub (cs, deg));
          Expect.that (tag ^ "-roots-of-unity", rem = oneVec);
          Expect.eq Int.toString (tag ^ "-irred-Qp", 1, fn () => List.length facs)
        end

      fun checkPadicFields (pInt : int, deg : int, expCount : int option, expMassSum : R.t option) =
        let
          val p = z pInt
          val f = P.makeField p
          val extsFull = PP.padicFields (p, deg, false)
          val extsPols = PP.padicFields (p, deg, true)
          val qf = RingCtx.ratFieldCtx
          val qr = #ring qf
          val massSum =
            List.foldl (fn (ext, acc) =>
              #add qr (acc, q (deg, #numAuto ext))) R.zero extsFull
          val totRamExts = List.filter (fn ext => #inertiaDeg ext = 1 andalso #ramIndex ext = deg) extsFull
          val serreMass =
            List.foldl (fn (ext, acc) =>
              let
                val c = #discVal ext - (deg - 1)
                val pTerm =
                  if c >= 0 then qz (z 1, ipow (p, c))
                  else qz (ipow (p, ~c), z 1)
                val term = #mul qr (q (deg, #numAuto ext), pTerm)
              in
                #add qr (acc, term)
              end) R.zero totRamExts
          val unramExts = List.filter (fn ext => #ramIndex ext = 1 andalso #inertiaDeg ext = deg) extsFull
          val tag = "padicFields-p" ^ Int.toString pInt ^ "-d" ^ Int.toString deg
        in
          Expect.eq Int.toString (tag ^ "-onlyPols-same-len",
            List.length extsFull, fn () => List.length extsPols);
          (case expCount of
             NONE => ()
           | SOME cnt => Expect.eq Int.toString (tag ^ "-count", cnt, fn () => List.length extsFull));
          (case expMassSum of
             NONE => ()
           | SOME ms => Expect.eq R.toString (tag ^ "-sum-deg/numAuto", ms, fn () => massSum));
          (* Exactly 1 unramified extension with discVal = 0, numAuto = deg *)
          Expect.eq Int.toString (tag ^ "-unram-count", 1, fn () => List.length unramExts);
          Expect.that (tag ^ "-unram-invariants",
            case unramExts of
              [u] => #discVal u = 0 andalso #numAuto u = deg
            | _ => false);
          (* Serre mass formula on totally ramified extensions *)
          Expect.eq R.toString (tag ^ "-serre-totram-mass", R.fromInt deg, fn () => serreMass);
          (* Every extension polynomial is monic of degree deg, irreducible over Q_p, e*f = deg, numAuto | deg *)
          List.app (fn ext =>
            let
              val poly = #definingPoly ext
              val cs = IntPoly.toCoeffs poly
              val facs = PP.factorPadic (f, poly, 8)
            in
              Expect.that (tag ^ "-ext-invariants",
                IntPoly.degree poly = deg andalso
                Vector.sub (cs, deg) = z 1 andalso
                #ramIndex ext * #inertiaDeg ext = deg andalso
                #numAuto ext >= 1 andalso
                deg mod #numAuto ext = 0 andalso
                #discVal ext >= 0 andalso
                List.length facs = 1 andalso
                #2 (hd facs) = 1)
            end) extsFull
        end
    in
      checkPolTeich (2, 1, 6);
      checkPolTeich (2, 3, 6);
      checkPolTeich (3, 2, 6);
      checkPolTeich (5, 2, 6);

      (* Degree 1 *)
      checkPadicFields (2, 1, SOME 1, SOME (R.fromInt 1));
      checkPadicFields (3, 1, SOME 1, SOME (R.fromInt 1));
      checkPadicFields (5, 1, SOME 1, SOME (R.fromInt 1));

      (* Degree 2 *)
      checkPadicFields (2, 2, SOME 7, SOME (R.fromInt 7));
      checkPadicFields (3, 2, SOME 3, SOME (R.fromInt 3));
      checkPadicFields (5, 2, SOME 3, SOME (R.fromInt 3));

      (* Degree 3 *)
      checkPadicFields (2, 3, SOME 2, SOME (R.fromInt 4));
      checkPadicFields (3, 3, SOME 10, SOME (R.fromInt 22));
      checkPadicFields (5, 3, SOME 2, SOME (R.fromInt 4));

      (* Degree 4: including p = 2 wild extensions *)
      checkPadicFields (2, 4, SOME 59, NONE);
      checkPadicFields (3, 4, SOME 5, SOME (R.fromInt 7));
      checkPadicFields (5, 4, SOME 7, SOME (R.fromInt 7));

      (* Degree 5 and 6 *)
      checkPadicFields (2, 5, SOME 2, NONE);
      checkPadicFields (3, 5, SOME 2, NONE);
      checkPadicFields (5, 5, SOME 26, NONE);
      checkPadicFields (2, 6, SOME 47, NONE);
      checkPadicFields (3, 6, SOME 75, NONE);
      checkPadicFields (5, 6, SOME 7, NONE)
    end

  (* ---- 8. Error handling ---- *)
  fun testErrors () =
    let
      val f3 = P.makeField (z 3)
      val f5 = P.makeField (z 5)
      val x3 = P.fromInt (f3, z 2, 5)
      val x5 = P.fromInt (f5, z 2, 5)
      val polyZero = IntPoly.fromCoeffs (Vector.fromList [])
      val polyGood = mkIntPoly [1, 0, 1]
    in
      expectMathError ("err-makeField-1", MathError.NotPrime, fn () => P.makeField (z 1));
      expectMathError ("err-makeField-0", MathError.NotPrime, fn () => P.makeField (z 0));
      expectMathError ("err-makeField-neg", MathError.NotPrime, fn () => P.makeField (z ~5));
      expectMathError ("err-makeField-4", MathError.NotPrime, fn () => P.makeField (z 4));
      expectMathError ("err-makeField-9", MathError.NotPrime, fn () => P.makeField (z 9));

      expectMathError ("err-fromInt-prec0", MathError.Precision, fn () => P.fromInt (f5, z 1, 0));
      expectMathError ("err-fromInt-prec-neg", MathError.Precision, fn () => P.fromInt (f5, z 1, ~2));
      expectMathError ("err-fromRat-prec0", MathError.Precision, fn () => P.fromRat (f5, R.one, 0));
      expectMathError ("err-changePrec-neg", MathError.Precision, fn () => P.changePrec (f5, x5, ~1));

      expectMathError ("err-newton-notprime", MathError.NotPrime, fn () => PP.newtonPoly (polyGood, z 4));
      expectMathError ("err-rootsPadic-zeroPoly", MathError.Domain, fn () => PP.rootsPadic (f5, polyZero, 4));
      expectMathError ("err-rootsPadic-prec0", MathError.Precision, fn () => PP.rootsPadic (f5, polyGood, 0));
      expectMathError ("err-padicAppr-zeroPoly", MathError.Domain, fn () => PP.padicAppr (f5, polyZero, x5, 4));
      expectMathError ("err-padicAppr-prec0", MathError.Precision, fn () => PP.padicAppr (f5, polyGood, x5, 0));
      expectMathError ("err-factorPadic-zeroPoly", MathError.Domain, fn () => PP.factorPadic (f5, polyZero, 4));
      expectMathError ("err-factorPadic-prec0", MathError.Precision, fn () => PP.factorPadic (f5, polyGood, 0));

      expectMathError ("err-polTeich-notprime", MathError.NotPrime, fn () => PP.polTeichmuller (z 6, 2, 4));
      expectMathError ("err-polTeich-deg0", MathError.Domain, fn () => PP.polTeichmuller (z 5, 0, 4));
      expectMathError ("err-polTeich-prec0", MathError.Precision, fn () => PP.polTeichmuller (z 5, 2, 0));

      expectMathError ("err-padicFields-notprime", MathError.NotPrime, fn () => PP.padicFields (z 9, 2, false));
      expectMathError ("err-padicFields-deg0", MathError.Domain, fn () => PP.padicFields (z 5, 0, false));

      (* Independent fields p1 <> p2 do not interfere *)
      Expect.that ("independent-p3-p5",
        P.prime f3 <> P.prime f5 andalso
        not (P.isZero (P.add (f3, x3, P.fromInt (f3, z 1, 5)))) andalso
        not (P.isZero (P.add (f5, x5, P.fromInt (f5, z 1, 5)))))
    end

  (* ---- 9. Audit regressions ---- *)
  fun testAuditRegressions () =
    let
      val f2 = P.makeField (z 2)
      val f5 = P.makeField (z 5)
      val f257 = P.makeField (z 257)
    in
      (* 1. sqrtOpt for p = 2 across prec = 3, 4, 5, 8, 12, 16 and u = 1 + 8*m (catches 2*k vs 2*k-1 bug) *)
      List.app (fn prec =>
        let
          val units = [1, 9, 17, 25, 33, 41, 49, 57]
        in
          List.app (fn u =>
            let
              val a = P.fromInt (f2, z u, prec)
              val tag = "sqrt2-p" ^ Int.toString prec ^ "-u" ^ Int.toString u
            in
              case P.sqrtOpt (f2, a) of
                NONE => Expect.fail (tag ^ ": expected SOME")
              | SOME s =>
                  let
                    val sq = P.pow (f2, s, z 2)
                  in
                    Expect.eq Int.toString (tag ^ "-relPrec", prec - 1, fn () => P.relPrec s);
                    Expect.that (tag ^ "-sq-exact", sq = a)
                  end
            end) units
        end) [3, 4, 5, 8, 12, 16];

      (* 2. gammaFaulhaberLargeP canonical unit invariant (1 <= unit < p^prec) *)
      let
        (* 514 = 2 * 257 has valn = 1, prec = 5 => absPrec = 6, so gamma has relPrec = 6 *)
        val g257_514 = P.gamma (f257, P.fromInt (f257, z 514, 5))
        (* Morita Gamma_257(514) = (-1)^514 * prod_{1<=j<514, 257 not| j} j mod 257^6 *)
        val mod6 = ipow (z 257, 6)
        fun morita514 (j, acc) =
          if j >= 514 then acc
          else if j = 257 then morita514 (j + 1, acc)
          else morita514 (j + 1, IntInf.mod (IntInf.* (acc, z j), mod6))
        val exp514 = P.fromInt (f257, morita514 (1, z 1), 6)
        val negG = P.neg (f257, g257_514)
      in
        Expect.eq Int.toString ("gamma-p257-514-relPrec", 6, fn () => P.relPrec g257_514);
        Expect.that ("gamma-p257-514-canonical-eq", g257_514 = exp514);
        Expect.that ("gamma-p257-514-neg-valid",
          P.isZero (P.add (f257, g257_514, negG)) andalso
          P.fromRat (f257, P.lift (f257, negG), 6) = negG)
      end;

      (* 3. teichmuller on non-units: valn > 0 -> Zero, valn < 0 -> Domain *)
      let
        val t5 = P.teichmuller (f5, P.fromInt (f5, z 5, 6))
        val tZero = P.teichmuller (f5, P.zero (f5, 5))
      in
        Expect.that ("teich-valn-pos-is-zero",
          P.isZero t5 andalso P.valuation t5 = 7);
        Expect.that ("teich-zero-pos-is-zero",
          P.isZero tZero andalso P.valuation tZero = 5);
        expectMathError ("teich-valn-neg", MathError.Domain,
          fn () => P.teichmuller (f5, P.fromRat (f5, q (1, 5), 6)));
        expectMathError ("teich-zero-neg", MathError.Domain,
          fn () => P.teichmuller (f5, P.zero (f5, ~1)))
      end;

      (* 4. lnGamma on Zero v (v >= 1), p = 2 at a = 1/2, and low precision rp <= v *)
      let
        val lgZero5 = P.lnGamma (f5, P.zero (f5, 5))
        val lgHalf2 = P.lnGamma (f2, P.fromRat (f2, q (1, 2), 12))
        val lgLow = P.lnGamma (f2, P.fromRat (f2, q (1, 4), 2))
        val lgHalfLow = P.lnGamma (f2, P.fromRat (f2, q (1, 2), 1))
      in
        Expect.that ("lnGamma-zero-pos", P.isZero lgZero5 andalso P.valuation lgZero5 = 5);
        expectMathError ("lnGamma-zero-0", MathError.Domain,
          fn () => P.lnGamma (f5, P.zero (f5, 0)));
        expectMathError ("lnGamma-zero-neg", MathError.Domain,
          fn () => P.lnGamma (f5, P.zero (f5, ~2)));
        Expect.that ("lnGamma-p2-half-is-zero", P.valuation lgHalf2 >= 10);
        Expect.that ("lnGamma-low-prec-no-fabrication",
          P.valuation lgLow + P.relPrec lgLow <= 0 andalso
          P.valuation lgHalfLow + P.relPrec lgHalfLow <= 0)
      end;

      (* 5. pow with huge exponent on unit (valn = 0) and valuation overflow on non-unit *)
      let
        val hugeExp = ipow (z 2, 80)
        val u5 = P.fromInt (f5, z 2, 6)
        val uPow = P.pow (f5, u5, hugeExp)
        (* By Euler/Fermat: 2^(2^80) mod 5^6 = 2^(2^80 mod (4*5^5)) mod 5^6 *)
        val phi5 = IntInf.* (z 4, ipow (z 5, 5))
        val redExp = IntInf.mod (hugeExp, phi5)
        val expected = P.pow (f5, u5, redExp)
      in
        Expect.that ("pow-huge-exp-unit", uPow = expected);
        expectMathError ("pow-huge-exp-nonunit-budget", MathError.Budget,
          fn () => P.pow (f5, P.fromInt (f5, z 5, 6), hugeExp))
      end;

      (* 6. sqrtnOpt with large n > p - 1 and gcd(n, p - 1) = 1 or > 1 *)
      let
        val u5 = P.fromInt (f5, z 3, 8)
        val u1 = P.fromInt (f5, z 1, 8)
      in
        (case P.sqrtnOpt (f5, u5, 1001) of
           NONE => Expect.fail "sqrtn-1001-p5: expected SOME"
         | SOME r => Expect.that ("sqrtn-1001-p5", padicAgreesTo (f5, P.pow (f5, r, z 1001), u5, 7)));
        (case P.sqrtnOpt (f5, u1, 2004) of
           NONE => Expect.fail "sqrtn-2004-p5: expected SOME"
         | SOME r => Expect.that ("sqrtn-2004-p5", padicAgreesTo (f5, P.pow (f5, r, z 2004), u1, 7)))
      end;

      (* 7. factorPadic on high-valuation roots (x^2 + 5^8) * (x - 2) does not fabricate precision *)
      let
        val pHigh = IntPoly.mul (mkIntPoly [390625, 0, 1], mkIntPoly [~2, 1])
        val facs = PP.factorPadic (f5, pHigh, 8)
      in
        checkFactorCase ("fac-p5-highval", f5, pHigh, 8, SOME 3);
        (* Check every linear factor (x - r) satisfies pHigh(r) = O(5^16) for the 5^4*i roots *)
        List.app (fn (fp, _) =>
          if padicPolyDeg fp = 1 then
            let
              val r = P.neg (f5, Vector.sub (fp, 0))
              val ev = evalIntPolyPadic (f5, pHigh, r, 16)
            in
              Expect.that ("fac-p5-highval-root-acc",
                P.valuation ev >= 8 + 2 * P.valuation r - 1)
            end
          else ()) facs
      end;

      (* 8. padicFields with large prime > 2^65 (no IntInf.toInt overflow) *)
      let
        val bigP = IntInf.+ (IntInf.* (z 6, ipow (z 2, 65)), z 1)
        val exts = PP.padicFields (bigP, 2, true)
      in
        Expect.eq Int.toString ("padicFields-bigP-deg2-count", 3, fn () => List.length exts)
      end;

      (* 9. Precision OOM guard *)
      expectMathError ("err-fromInt-huge-prec", MathError.Precision,
        fn () => P.fromInt (f5, z 1, 10000000));
      expectMathError ("err-changePrec-huge", MathError.Precision,
        fn () => P.changePrec (f5, P.fromInt (f5, z 1, 4), 10000000));
      expectMathError ("err-rootsPadic-huge-prec", MathError.Precision,
        fn () => PP.rootsPadic (f5, mkIntPoly [1, 0, 1], 10000000));
      expectMathError ("err-factorPadic-huge-prec", MathError.Precision,
        fn () => PP.factorPadic (f5, mkIntPoly [1, 0, 1], 10000000));
      expectMathError ("err-polTeich-huge-prec", MathError.Precision,
        fn () => PP.polTeichmuller (z 5, 2, 10000000))
    end

  val tests =
    Test.describe "math/padic/padic"
      [Test.it "padic-construction" testPadicConstruction,
       Test.it "padic-arithmetic" testPadicArithmetic,
       Test.it "padic-teichmuller-roots" testTeichmullerAndRoots,
       Test.it "padic-transcendental" testTranscendental,
       Test.it "padicpoly-newton-roots-appr" testNewtonAndRoots,
       Test.it "padicpoly-factor-split-unram" testFactorSplitUnram,
       Test.it "padicpoly-factor-ram-wild" testFactorRamWild,
       Test.it "padicpoly-teich-fields" testTeichPolyAndFields,
       Test.it "errors" testErrors,
       Test.it "padicpoly-factor-nonmonic" testFactorNonMonic,
       Test.it "padicpoly-factor-repeated" testFactorRepeated,
       Test.it "audit-regressions" testAuditRegressions]
end

structure PadicTestMain =
  Main (struct val name = "math/padic/padic" val tests = PadicTest.tests end)
val () = PadicTestMain.main ()
