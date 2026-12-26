(* libraries: test/unit rational collections io math/algebra *)
(* M3 black-box acceptance tests for lib/math/algebra core modules:
   MathError, MathBudget, MathAlg (IntRing, RatField, Gf2Field, MathPrimeFieldFn),
   RingCtx (contexts, generic ops, polyQuotientRing), MathBits, and MathData. *)

structure AlgebraCoreTest =
struct
  structure R = Rational

  fun z (n : int) : IntInf.int = IntInf.fromInt n

  fun zs (s : string) : IntInf.int =
    case IntInf.fromString s of
      SOME v => v
    | NONE => Expect.fail ("bad IntInf literal: " ^ s)

  fun q (n : int, d : int) : R.t = R.make (z n, z d)

  fun zpow2 (e : int) : IntInf.int = IntInf.<< (z 1, Word.fromInt e)

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    Expect.raises
      (label,
       fn MathError.Error {kind, ...} => kind = expected | _ => false,
       f)

  fun vecEq (eqElem : 'a * 'a -> bool) (a : 'a vector, b : 'a vector) : bool =
    let
      val na = Vector.length a
    in
      na = Vector.length b andalso
      let
        fun go i =
          if i >= na then true
          else eqElem (Vector.sub (a, i), Vector.sub (b, i)) andalso go (i + 1)
      in
        go 0
      end
    end

  fun datumEq (a : MathData.datum, b : MathData.datum) : bool =
    case (a, b) of
      (MathData.DInt x, MathData.DInt y) => x = y
    | (MathData.DRat x, MathData.DRat y) => R.compare (x, y) = EQUAL
    | (MathData.DStr x, MathData.DStr y) => x = y
    | (MathData.DVec xs, MathData.DVec ys) => vecEq datumEq (xs, ys)
    | (MathData.DVecSmall xs, MathData.DVecSmall ys) => vecEq (fn (x, y) => x = y) (xs, ys)
    | (MathData.DVar x, MathData.DVar y) => x = y
    | (MathData.DAdd (x1, x2), MathData.DAdd (y1, y2)) => datumEq (x1, y1) andalso datumEq (x2, y2)
    | (MathData.DSub (x1, x2), MathData.DSub (y1, y2)) => datumEq (x1, y1) andalso datumEq (x2, y2)
    | (MathData.DMul (x1, x2), MathData.DMul (y1, y2)) => datumEq (x1, y1) andalso datumEq (x2, y2)
    | (MathData.DPow (x1, e1), MathData.DPow (y1, e2)) => e1 = e2 andalso datumEq (x1, y1)
    | (MathData.DNeg x, MathData.DNeg y) => datumEq (x, y)
    | _ => false

  fun datumShow (d : MathData.datum) : string =
    case d of
      MathData.DInt x => "DInt(" ^ IntInf.toString x ^ ")"
    | MathData.DRat r => "DRat(" ^ R.toString r ^ ")"
    | MathData.DStr s => "DStr(\"" ^ s ^ "\")"
    | MathData.DVec xs =>
        "DVec[" ^ String.concatWith ", " (List.tabulate (Vector.length xs, fn i => datumShow (Vector.sub (xs, i)))) ^ "]"
    | MathData.DVecSmall xs =>
        "DVecSmall[" ^ String.concatWith ", " (List.tabulate (Vector.length xs, fn i => Int.toString (Vector.sub (xs, i)))) ^ "]"
    | MathData.DVar v => "DVar(" ^ v ^ ")"
    | MathData.DAdd (a, b) => "DAdd(" ^ datumShow a ^ ", " ^ datumShow b ^ ")"
    | MathData.DSub (a, b) => "DSub(" ^ datumShow a ^ ", " ^ datumShow b ^ ")"
    | MathData.DMul (a, b) => "DMul(" ^ datumShow a ^ ", " ^ datumShow b ^ ")"
    | MathData.DPow (a, e) => "DPow(" ^ datumShow a ^ ", " ^ Int.toString e ^ ")"
    | MathData.DNeg a => "DNeg(" ^ datumShow a ^ ")"

  (* ---- 1. MathError ---- *)
  fun testMathError () =
    let
      val kinds =
        [(MathError.Domain, "domain"),
         (MathError.DivByZero, "div-by-zero"),
         (MathError.Singular, "singular"),
         (MathError.NotPrime, "not-prime"),
         (MathError.NotIrreducible, "not-irreducible"),
         (MathError.DimensionMismatch, "dimension-mismatch"),
         (MathError.RingMismatch, "ring-mismatch"),
         (MathError.Precision, "precision"),
         (MathError.Budget, "budget"),
         (MathError.DataMissing, "data-missing"),
         (MathError.Unsupported, "unsupported")]
    in
      List.app
        (fn (k, expectedStr) =>
          (Expect.eq (fn s => s) ("kindToString-" ^ expectedStr, expectedStr, fn () => MathError.kindToString k);
           let
             val caught =
               (MathError.raiseError (k, "Test.op", "bad input"); NONE)
               handle MathError.Error payload => SOME payload
           in
             case caught of
               NONE => Expect.fail ("raiseError did not raise for " ^ expectedStr)
             | SOME {kind, oper, msg} =>
                 (Expect.that ("raiseError-kind-" ^ expectedStr, kind = k);
                  Expect.eq (fn s => s) ("raiseError-oper-" ^ expectedStr, "Test.op", fn () => oper);
                  Expect.eq (fn s => s) ("raiseError-msg-" ^ expectedStr, "bad input", fn () => msg);
                  Expect.eq (fn s => s) ("format-" ^ expectedStr,
                    "Test.op [" ^ expectedStr ^ "]: bad input",
                    fn () => MathError.format {kind = kind, oper = oper, msg = msg}))
           end))
        kinds;
      Expect.eq (fn s => s) ("format-empty-oper", "domain: bad",
        fn () => MathError.format {kind = MathError.Domain, oper = "", msg = "bad"});
      Expect.that ("provenance-distinct", MathError.Proven <> MathError.Probable);
      Expect.that ("grh-distinct", MathError.Unconditional <> MathError.AssumedGRH);
      Expect.that ("rigor-distinct", MathError.Certified <> MathError.Heuristic)
    end

  (* ---- 2. MathBudget ---- *)
  fun testMathBudget () =
    let
      val defB = MathBudget.default
      val strB = MathBudget.strict16MiB

      fun checkBudgetBounds (tag : string, b : MathBudget.t) : unit =
        (Expect.that (tag ^ "-pos",
           #maxBits b > 0 andalso #maxDegree b > 0 andalso #maxMatrixDim b > 0
           andalso #maxSeriesTerms b > 0 andalso #maxIters b > 0
           andalso #maxFactorWork b > 0 andalso #maxDataBytes b > 0);
         MathBudget.checkBits (b, "test", 1);
         MathBudget.checkBits (b, "test", #maxBits b);
         expectMathError (tag ^ "-bits-0", MathError.Budget, fn () => MathBudget.checkBits (b, "test", 0));
         expectMathError (tag ^ "-bits-neg", MathError.Budget, fn () => MathBudget.checkBits (b, "test", ~1));
         expectMathError (tag ^ "-bits-over", MathError.Budget, fn () => MathBudget.checkBits (b, "test", #maxBits b + 1));

         MathBudget.checkDegree (b, "test", 0);
         MathBudget.checkDegree (b, "test", #maxDegree b);
         expectMathError (tag ^ "-deg-neg", MathError.Budget, fn () => MathBudget.checkDegree (b, "test", ~1));
         expectMathError (tag ^ "-deg-over", MathError.Budget, fn () => MathBudget.checkDegree (b, "test", #maxDegree b + 1));

         MathBudget.checkMatrixDim (b, "test", 0, 0);
         MathBudget.checkMatrixDim (b, "test", #maxMatrixDim b, #maxMatrixDim b);
         expectMathError (tag ^ "-mat-negr", MathError.Budget, fn () => MathBudget.checkMatrixDim (b, "test", ~1, 0));
         expectMathError (tag ^ "-mat-negc", MathError.Budget, fn () => MathBudget.checkMatrixDim (b, "test", 0, ~1));
         expectMathError (tag ^ "-mat-overr", MathError.Budget, fn () => MathBudget.checkMatrixDim (b, "test", #maxMatrixDim b + 1, 1));
         expectMathError (tag ^ "-mat-overc", MathError.Budget, fn () => MathBudget.checkMatrixDim (b, "test", 1, #maxMatrixDim b + 1));

         MathBudget.checkSeriesTerms (b, "test", 0);
         MathBudget.checkSeriesTerms (b, "test", #maxSeriesTerms b);
         expectMathError (tag ^ "-ser-neg", MathError.Budget, fn () => MathBudget.checkSeriesTerms (b, "test", ~1));
         expectMathError (tag ^ "-ser-over", MathError.Budget, fn () => MathBudget.checkSeriesTerms (b, "test", #maxSeriesTerms b + 1));

         MathBudget.checkDataBytes (b, "test", 0);
         MathBudget.checkDataBytes (b, "test", #maxDataBytes b);
         expectMathError (tag ^ "-bytes-neg", MathError.Budget, fn () => MathBudget.checkDataBytes (b, "test", ~1));
         expectMathError (tag ^ "-bytes-over", MathError.Budget, fn () => MathBudget.checkDataBytes (b, "test", #maxDataBytes b + 1)))
    in
      Expect.that ("strict-le-default",
        #maxBits strB < #maxBits defB
        andalso #maxDegree strB < #maxDegree defB
        andalso #maxMatrixDim strB < #maxMatrixDim defB
        andalso #maxSeriesTerms strB < #maxSeriesTerms defB
        andalso #maxIters strB < #maxIters defB
        andalso #maxFactorWork strB < #maxFactorWork defB
        andalso #maxDataBytes strB < #maxDataBytes defB);
      checkBudgetBounds ("default", defB);
      checkBudgetBounds ("strict16MiB", strB)
    end

  (* ---- 3. MathAlg: IntRing, RatField, Gf2Field, PrimeFieldFn ---- *)
  structure PF5 = MathPrimeFieldFn (val modulus = IntInf.fromInt 5)
  structure PF7 = MathPrimeFieldFn (val modulus = IntInf.fromInt 7)
  structure PF65537 = MathPrimeFieldFn (val modulus = IntInf.fromInt 65537)
  structure PF2p64m59 = MathPrimeFieldFn (val modulus = Option.valOf (IntInf.fromString "18446744073709551557"))
  structure PFGt2p64 = MathPrimeFieldFn (val modulus = Option.valOf (IntInf.fromString "18446744073709551629"))

  structure PFComp15 = MathPrimeFieldFn (val modulus = IntInf.fromInt 15)
  structure PFComp561 = MathPrimeFieldFn (val modulus = IntInf.fromInt 561)
  structure PFCompPseudo = MathPrimeFieldFn (val modulus = Option.valOf (IntInf.fromString "341550071728321"))
  structure PFBad1 = MathPrimeFieldFn (val modulus = IntInf.fromInt 1)
  structure PFBad0 = MathPrimeFieldFn (val modulus = IntInf.fromInt 0)
  structure PFBadNeg = MathPrimeFieldFn (val modulus = IntInf.fromInt (~7))

  structure Z = MathAlg.IntRing
  structure Q = MathAlg.RatField
  structure F2 = MathAlg.Gf2Field

  fun testIntAndRatAndGf2 () =
    let
      val {g = g48, u = u48, v = v48} = Z.gcdExt (z ~48, z 18)
      val {unitPart = upNeg, canonical = canNeg} = Z.unitNormal (z ~15)
      val {unitPart = upZero, canonical = canZero} = Z.unitNormal (z 0)
    in
      (* IntRing *)
      Expect.that ("Z.isZero", Z.isZero Z.zero andalso not (Z.isZero Z.one));
      Expect.that ("Z.isOne", Z.isOne Z.one andalso not (Z.isOne Z.zero));
      Expect.eq IntInf.toString ("Z.char", z 0, fn () => Z.characteristic);
      Expect.eq (fn s => s) ("Z.toString-neg", "-42", fn () => Z.toString (z ~42));
      Expect.that ("Z.compare", Z.compare (z ~5, z 3) = LESS andalso Z.compare (z 4, z 4) = EQUAL);
      Expect.eq IntInf.toString ("Z.add", z 5, fn () => Z.add (z ~7, z 12));
      Expect.eq IntInf.toString ("Z.sub", z ~19, fn () => Z.sub (z ~7, z 12));
      Expect.eq IntInf.toString ("Z.neg", z 7, fn () => Z.neg (z ~7));
      Expect.eq IntInf.toString ("Z.mul", z ~84, fn () => Z.mul (z ~7, z 12));
      Expect.eq IntInf.toString ("Z.pow-0", z 1, fn () => Z.pow (z 0, z 0));
      Expect.eq IntInf.toString ("Z.pow-5", z ~32, fn () => Z.pow (z ~2, z 5));
      expectMathError ("Z.pow-neg", MathError.Domain, fn () => Z.pow (z 2, z ~1));
      Expect.that ("Z.invOpt-1", Z.invOpt (z 1) = SOME (z 1));
      Expect.that ("Z.invOpt-neg1", Z.invOpt (z ~1) = SOME (z ~1));
      Expect.that ("Z.invOpt-0", Z.invOpt (z 0) = NONE);
      Expect.that ("Z.invOpt-2", Z.invOpt (z 2) = NONE);
      Expect.that ("Z.exactDiv-ok", Z.exactDiv (z ~12, z ~3) = SOME (z 4));
      Expect.that ("Z.exactDiv-no", Z.exactDiv (z 12, z 5) = NONE);
      Expect.that ("Z.exactDiv-0", Z.exactDiv (z 5, z 0) = NONE);
      Expect.that ("Z.unitNormal-neg", upNeg = z ~1 andalso canNeg = z 15);
      Expect.that ("Z.unitNormal-0", upZero = z 1 andalso canZero = z 0);
      List.app
        (fn (a, b) =>
          let
            val (qv, rv) = Z.divRem (a, b)
          in
            Expect.that ("Z.divRem-id-" ^ IntInf.toString a ^ "/" ^ IntInf.toString b,
              IntInf.+ (IntInf.* (qv, b), rv) = a
              andalso IntInf.>= (rv, z 0)
              andalso IntInf.< (rv, IntInf.abs b))
          end)
        [(z 7, z 3), (z ~7, z 3), (z 7, z ~3), (z ~7, z ~3), (z 0, z 5)];
      expectMathError ("Z.divRem-0", MathError.DivByZero, fn () => Z.divRem (z 5, z 0));
      Expect.eq IntInf.toString ("Z.gcd", z 6, fn () => Z.gcd (z ~48, z 18));
      Expect.eq IntInf.toString ("Z.gcd-0", z 7, fn () => Z.gcd (z 0, z ~7));
      Expect.that ("Z.gcdExt", g48 = z 6 andalso IntInf.+ (IntInf.* (u48, z ~48), IntInf.* (v48, z 18)) = g48);
      Expect.eq IntInf.toString ("Z.lcm", z 30, fn () => Z.lcm (z ~6, z 15));
      Expect.eq IntInf.toString ("Z.lcm-0", z 0, fn () => Z.lcm (z 0, z 5));

      (* RatField *)
      Expect.that ("Q.isZero", Q.isZero Q.zero andalso not (Q.isZero Q.one));
      Expect.eq IntInf.toString ("Q.char", z 0, fn () => Q.characteristic);
      Expect.eq Int.toString ("Q.sign-neg", ~1, fn () => Q.sign (q (~3, 5)));
      Expect.eq Int.toString ("Q.sign-0", 0, fn () => Q.sign Q.zero);
      Expect.eq Int.toString ("Q.sign-pos", 1, fn () => Q.sign (q (3, 5)));
      Expect.equal (Q.equal, Q.toString) ("Q.abs", q (3, 5), fn () => Q.abs (q (~3, 5)));
      Expect.equal (Q.equal, Q.toString) ("Q.add", q (5, 6), fn () => Q.add (q (1, 2), q (1, 3)));
      Expect.equal (Q.equal, Q.toString) ("Q.sub", q (1, 6), fn () => Q.sub (q (1, 2), q (1, 3)));
      Expect.equal (Q.equal, Q.toString) ("Q.mul", q (~1, 6), fn () => Q.mul (q (~1, 2), q (1, 3)));
      Expect.equal (Q.equal, Q.toString) ("Q.inv", q (~5, 3), fn () => Q.inv (q (~3, 5)));
      Expect.equal (Q.equal, Q.toString) ("Q.divF", q (3, 2), fn () => Q.divF (q (1, 2), q (1, 3)));
      Expect.equal (Q.equal, Q.toString) ("Q.pow", q (8, 27), fn () => Q.pow (q (2, 3), z 3));
      Expect.equal (Q.equal, Q.toString) ("Q.fromRational", q (7, 9), fn () => Q.fromRational (q (7, 9)));
      expectMathError ("Q.inv-0", MathError.DivByZero, fn () => Q.inv Q.zero);
      expectMathError ("Q.divF-0", MathError.DivByZero, fn () => Q.divF (Q.one, Q.zero));
      expectMathError ("Q.pow-neg", MathError.Domain, fn () => Q.pow (Q.one, z ~1));

      (* Gf2Field *)
      Expect.eq IntInf.toString ("F2.prime", z 2, fn () => F2.prime);
      Expect.eq Int.toString ("F2.degree", 1, fn () => F2.degree);
      Expect.eq IntInf.toString ("F2.order", z 2, fn () => F2.order);
      Expect.eq IntInf.toString ("F2.char", z 2, fn () => F2.characteristic);
      Expect.that ("F2.primRoot", F2.equal (F2.primRoot, F2.one));
      Expect.that ("F2.add-xor",
        F2.isZero (F2.add (F2.one, F2.one))
        andalso F2.isOne (F2.add (F2.one, F2.zero))
        andalso F2.isZero (F2.sub (F2.one, F2.one))
        andalso F2.isOne (F2.neg F2.one));
      Expect.that ("F2.fromInt",
        F2.isZero (F2.fromInt (z ~4)) andalso F2.isOne (F2.fromInt (z ~3)));
      Expect.that ("F2.fromRational-ok", F2.isOne (F2.fromRational (q (3, 5))));
      expectMathError ("F2.fromRational-even-den", MathError.DivByZero, fn () => F2.fromRational (q (1, 2)));
      expectMathError ("F2.inv-0", MathError.DivByZero, fn () => F2.inv F2.zero);
      Expect.that ("F2.frobenius", F2.equal (F2.frobenius (F2.one, 3), F2.one))
    end

  fun testPrimeFieldFn () =
    let
      (* F_7 exhaustive checks *)
      fun checkAll7 k =
        if k >= 7 then true
        else
          let
            val a = PF7.fromInt (z k)
            val invA = PF7.inv a
            val frob0 = PF7.frobenius (a, 0)
            val frob1 = PF7.frobenius (a, 1)
            val frob2 = PF7.frobenius (a, 2)
          in
            PF7.isOne (PF7.mul (a, invA))
            andalso PF7.equal (frob0, a)
            andalso PF7.equal (frob1, PF7.pow (a, z 7))
            andalso PF7.equal (frob2, PF7.pow (a, z 49))
            andalso checkAll7 (k + 1)
          end
      val g7 = PF7.primRoot
      fun powersCount (cur, steps) =
        if steps = 6 then PF7.isOne cur
        else if PF7.isOne cur then false
        else powersCount (PF7.mul (cur, g7), steps + 1)
    in
      Expect.eq IntInf.toString ("PF7.prime", z 7, fn () => PF7.prime);
      Expect.eq Int.toString ("PF7.degree", 1, fn () => PF7.degree);
      Expect.eq IntInf.toString ("PF7.order", z 7, fn () => PF7.order);
      Expect.that ("PF7.exhaustive-inv-frobenius", checkAll7 1);
      Expect.that ("PF7.frobenius-0", PF7.isZero (PF7.frobenius (PF7.zero, 2)));
      Expect.that ("PF7.primRoot-order-6", not (PF7.isZero g7) andalso powersCount (g7, 1));
      Expect.that ("PF7.fromRational-1/2", PF7.equal (PF7.fromRational (q (1, 2)), PF7.fromInt (z 4)));
      expectMathError ("PF7.inv-0", MathError.DivByZero, fn () => PF7.inv PF7.zero);
      expectMathError ("PF7.fromRational-1/7", MathError.DivByZero, fn () => PF7.fromRational (q (1, 7)));
      expectMathError ("PF7.pow-neg", MathError.Domain, fn () => PF7.pow (PF7.one, z ~1));

      (* F_65537 checks *)
      let
        val p = z 65537
        val a = PF65537.fromInt (z 12345)
        val g = PF65537.primRoot
        val p3 = IntInf.* (IntInf.* (p, p), p)
      in
        Expect.eq IntInf.toString ("PF65537.prime", p, fn () => PF65537.prime);
        Expect.that ("PF65537.inv", PF65537.isOne (PF65537.mul (a, PF65537.inv a)));
        Expect.that ("PF65537.primRoot-order",
          PF65537.isOne (PF65537.pow (g, z 65536))
          andalso not (PF65537.isOne (PF65537.pow (g, z 32768))));
        Expect.that ("PF65537.frobenius",
          PF65537.equal (PF65537.frobenius (a, 3), a)
          andalso PF65537.equal (PF65537.frobenius (a, 3), PF65537.pow (a, p3)));
        Expect.that ("PF65537.fromRational",
          PF65537.equal (PF65537.mul (PF65537.fromRational (q (3, 10)), PF65537.fromInt (z 10)),
                         PF65537.fromInt (z 3)))
      end;

      (* F_(2^64 - 59) checks *)
      let
        val p = zs "18446744073709551557"
        val pm1 = IntInf.- (p, z 1)
        val a = PF2p64m59.fromInt (zs "9876543210987654321")
        val g = PF2p64m59.primRoot
      in
        Expect.eq IntInf.toString ("PF2p64m59.prime", p, fn () => PF2p64m59.prime);
        Expect.that ("PF2p64m59.inv", PF2p64m59.isOne (PF2p64m59.mul (a, PF2p64m59.inv a)));
        Expect.that ("PF2p64m59.primRoot",
          not (PF2p64m59.isZero g)
          andalso PF2p64m59.isOne (PF2p64m59.pow (g, pm1))
          andalso not (PF2p64m59.isOne (PF2p64m59.pow (g, IntInf.quot (pm1, z 2)))));
        Expect.that ("PF2p64m59.frobenius",
          PF2p64m59.equal (PF2p64m59.frobenius (a, 2), a)
          andalso PF2p64m59.equal (PF2p64m59.frobenius (a, 1), PF2p64m59.pow (a, p)))
      end;

      (* F_(2^64 + 13) strictly > 2^64 checks *)
      let
        val p = zs "18446744073709551629"
        val pm1 = IntInf.- (p, z 1)
        val a = PFGt2p64.fromInt (zs "123456789012345678901")
        val g = PFGt2p64.primRoot
      in
        Expect.eq IntInf.toString ("PFGt2p64.prime", p, fn () => PFGt2p64.prime);
        Expect.that ("PFGt2p64.inv", PFGt2p64.isOne (PFGt2p64.mul (a, PFGt2p64.inv a)));
        Expect.that ("PFGt2p64.primRoot",
          not (PFGt2p64.isZero g)
          andalso PFGt2p64.isOne (PFGt2p64.pow (g, pm1))
          andalso not (PFGt2p64.isOne (PFGt2p64.pow (g, IntInf.quot (pm1, z 2))))
          andalso not (PFGt2p64.isOne (PFGt2p64.pow (g, IntInf.quot (pm1, z 3)))));
        Expect.that ("PFGt2p64.frobenius",
          PFGt2p64.equal (PFGt2p64.frobenius (a, 5), a)
          andalso PFGt2p64.equal (PFGt2p64.frobenius (a, 1), PFGt2p64.pow (a, p)))
      end;

      (* Invalid moduli raise NotPrime or Domain *)
      expectMathError ("PFComp15-NotPrime", MathError.NotPrime, fn () => PFComp15.fromInt (z 3));
      expectMathError ("PFComp561-NotPrime", MathError.NotPrime, fn () => PFComp561.inv PFComp561.one);
      expectMathError ("PFCompPseudo-NotPrime", MathError.NotPrime, fn () => PFCompPseudo.add (PFCompPseudo.one, PFCompPseudo.one));
      expectMathError ("PFBad1-Domain", MathError.Domain, fn () => PFBad1.fromInt (z 0));
      expectMathError ("PFBad0-Domain", MathError.Domain, fn () => PFBad0.fromInt (z 0));
      expectMathError ("PFBadNeg-Domain", MathError.Domain, fn () => PFBadNeg.fromInt (z 1))
    end

  (* ---- 4. RingCtx ---- *)
  fun testRingCtx () =
    let
      val zRing = RingCtx.intRingCtx
      val zEuc = RingCtx.intEuclideanCtx
      val qField = RingCtx.ratFieldCtx
      val f2Ctx = RingCtx.gf2FiniteFieldCtx
      val qEuc = RingCtx.fieldToEuclidean qField
      val f2Euc = RingCtx.fieldToEuclidean (#field f2Ctx)

      (* Build F_5 field_ctx from PF5 *)
      val f5Ring : PF5.t RingCtx.ring_ctx = {
        name = "F_5",
        isCommutative = true,
        characteristic = PF5.characteristic,
        zero = PF5.zero,
        one = PF5.one,
        isZero = PF5.isZero,
        equal = PF5.equal,
        compare = PF5.compare,
        toString = PF5.toString,
        add = PF5.add,
        sub = PF5.sub,
        neg = PF5.neg,
        mul = PF5.mul,
        fromInt = PF5.fromInt,
        invOpt = PF5.invOpt
      }
      val f5Field : PF5.t RingCtx.field_ctx = {
        ring = f5Ring,
        inv = PF5.inv,
        divF = PF5.divF,
        fromRational = PF5.fromRational
      }

      (* F_5[x]/(x^2 + 2): irreducible over F_5 -> finite field of 25 elements *)
      val f5Mod = Vector.fromList [PF5.fromInt (z 2), PF5.zero, PF5.one]
      val qF5 = RingCtx.polyQuotientRing f5Field (f5Mod, "x")
      val xF5 = Vector.fromList [PF5.zero, PF5.one]
      val onePlusXF5 = Vector.fromList [PF5.one, PF5.one]
      val twoXPlus4F5 = Vector.fromList [PF5.fromInt (z 4), PF5.fromInt (z 2)]

      (* F_5[x]/(x^2 - 1): reducible -> zero divisors *)
      val f5RedMod = Vector.fromList [PF5.fromInt (z 4), PF5.zero, PF5.one]
      val qF5Red = RingCtx.polyQuotientRing f5Field (f5RedMod, "x")
      val xMinus1 = Vector.fromList [PF5.fromInt (z 4), PF5.one]

      (* Q[x]/(x^2 - 2): quadratic number field Q(sqrt(2)) *)
      val qMod = Vector.fromList [q (~2, 1), R.zero, R.one]
      val qSqrt2 = RingCtx.polyQuotientRing qField (qMod, "s")
      val s = Vector.fromList [R.zero, R.one]
      val onePlusS = Vector.fromList [R.one, R.one]
      val neg1PlusS = Vector.fromList [q (~1, 1), R.one]
      val threeMinus2S = Vector.fromList [q (3, 1), q (~2, 1)]
    in
      (* Built-in contexts *)
      Expect.that ("intRingCtx-props",
        #isCommutative zRing andalso #characteristic zRing = z 0
        andalso #isZero zRing (#zero zRing)
        andalso #equal zRing (#add zRing (z 3, z ~5), z ~2)
        andalso #invOpt zRing (z 2) = NONE
        andalso #invOpt zRing (z ~1) = SOME (z ~1));
      Expect.that ("intEuclideanCtx-ops",
        #gcd zEuc (z 24, z ~18) = z 6
        andalso #exactDiv zEuc (z 20, z ~4) = SOME (z ~5)
        andalso #divRem zEuc (z 17, z 5) = (z 3, z 2));
      Expect.that ("ratFieldCtx-ops",
        R.compare (#inv qField (q (2, 3)), q (3, 2)) = EQUAL
        andalso R.compare (#divF qField (q (2, 3), q (4, 9)), q (3, 2)) = EQUAL
        andalso R.compare (#fromRational qField (q (~5, 7)), q (~5, 7)) = EQUAL);
      Expect.that ("gf2FiniteFieldCtx-ops",
        #prime f2Ctx = z 2 andalso #degree f2Ctx = 1 andalso #order f2Ctx = z 2
        andalso #primRoot f2Ctx = true
        andalso #frobenius f2Ctx (true, 2) = true
        andalso #add (#ring (#field f2Ctx)) (true, true) = false);

      (* Generic ops: pow, sum, prod, lcm, fieldToEuclidean *)
      Expect.eq IntInf.toString ("pow-Z-pos", z 1024, fn () => RingCtx.pow zRing (z 2, z 10));
      Expect.eq IntInf.toString ("pow-Z-0", z 1, fn () => RingCtx.pow zRing (z 0, z 0));
      Expect.eq IntInf.toString ("pow-Z-neg1", z ~1, fn () => RingCtx.pow zRing (z ~1, z ~3));
      expectMathError ("pow-Z-nonunit", MathError.DivByZero, fn () => RingCtx.pow zRing (z 2, z ~1));
      Expect.equal (Q.equal, R.toString) ("pow-Q-neg", q (27, 8),
        fn () => RingCtx.pow (#ring qField) (q (2, 3), z ~3));
      expectMathError ("pow-Q-0-neg", MathError.DivByZero,
        fn () => RingCtx.pow (#ring qField) (R.zero, z ~1));

      Expect.eq IntInf.toString ("sum-empty", z 0, fn () => RingCtx.sum zRing []);
      Expect.eq IntInf.toString ("sum-list", z 8, fn () => RingCtx.sum zRing [z 1, z 2, z ~5, z 10]);
      Expect.eq IntInf.toString ("prod-empty", z 1, fn () => RingCtx.prod zRing []);
      Expect.eq IntInf.toString ("prod-list", z ~24, fn () => RingCtx.prod zRing [z 2, z 3, z ~4]);
      Expect.eq IntInf.toString ("lcm-Z", z 36, fn () => RingCtx.lcm zEuc (z ~12, z 18));
      Expect.eq IntInf.toString ("lcm-Z-0", z 0, fn () => RingCtx.lcm zEuc (z 0, z 5));

      Expect.that ("fieldToEuclidean-Q",
        #exactDiv qEuc (q (2, 3), q (4, 5)) = SOME (q (5, 6))
        andalso #exactDiv qEuc (R.one, R.zero) = NONE
        andalso #divRem qEuc (q (3, 2), q (1, 4)) = (q (6, 1), R.zero)
        andalso R.compare (#gcd qEuc (q (2, 3), R.zero), R.one) = EQUAL
        andalso R.compare (RingCtx.lcm qEuc (q (2, 3), q (4, 5)), R.one) = EQUAL);
      Expect.that ("fieldToEuclidean-F2",
        #gcd f2Euc (false, false) = false
        andalso #gcd f2Euc (true, false) = true
        andalso #exactDiv f2Euc (true, false) = NONE);

      (* polyQuotientRing over F_5[x]/(x^2 + 2) *)
      Expect.eq IntInf.toString ("F5[x]/(x^2+2)-char", z 5, fn () => #characteristic qF5);
      Expect.that ("F5[x]/(x^2+2)-x2=-2",
        #equal qF5 (#mul qF5 (xF5, xF5), #fromInt qF5 (z 3)));
      Expect.that ("F5[x]/(x^2+2)-(x+1)^2",
        #equal qF5 (RingCtx.pow qF5 (onePlusXF5, z 2), twoXPlus4F5));
      (case #invOpt qF5 onePlusXF5 of
         NONE => Expect.fail "1 + x should be invertible in F_5[x]/(x^2 + 2)"
       | SOME invEl =>
           (Expect.that ("F5[x]/(x^2+2)-inv", #equal qF5 (#mul qF5 (onePlusXF5, invEl), #one qF5));
            Expect.that ("F5[x]/(x^2+2)-pow-neg",
              #equal qF5 (RingCtx.pow qF5 (onePlusXF5, z ~2), #mul qF5 (invEl, invEl)))));
      Expect.that ("F5[x]/(x^2+2)-inv-0", #invOpt qF5 (#zero qF5) = NONE);
      Expect.that ("F5[x]/(x^2-1)-zero-div",
        #isZero qF5Red (#mul qF5Red (xMinus1, onePlusXF5))
        andalso #invOpt qF5Red xMinus1 = NONE);

      (* polyQuotientRing over Q[x]/(x^2 - 2) *)
      Expect.eq IntInf.toString ("Q[s]/(s^2-2)-char", z 0, fn () => #characteristic qSqrt2);
      Expect.that ("Q[s]/(s^2-2)-s^2=2",
        #equal qSqrt2 (#mul qSqrt2 (s, s), #fromInt qSqrt2 (z 2)));
      (case #invOpt qSqrt2 onePlusS of
         NONE => Expect.fail "1 + s should be invertible in Q[s]/(s^2 - 2)"
       | SOME invS =>
           Expect.that ("Q[s]/(s^2-2)-inv(1+s)", #equal qSqrt2 (invS, neg1PlusS)));
      Expect.that ("Q[s]/(s^2-2)-(1+s)^(-2)=3-2s",
        #equal qSqrt2 (RingCtx.pow qSqrt2 (onePlusS, z ~2), threeMinus2S));
      Expect.that ("Q[s]/(s^2-2)-toString",
        String.size (#toString qSqrt2 onePlusS) > 0);

      (* polyQuotientRing domain errors *)
      expectMathError ("polyQuotientRing-empty", MathError.Domain,
        fn () => RingCtx.polyQuotientRing qField (Vector.fromList [], "x"));
      expectMathError ("polyQuotientRing-const", MathError.Domain,
        fn () => RingCtx.polyQuotientRing qField (Vector.fromList [q (5, 1)], "x"));
      expectMathError ("polyQuotientRing-padded-const", MathError.Domain,
        fn () => RingCtx.polyQuotientRing qField (Vector.fromList [q (5, 1), R.zero, R.zero], "x"))
    end

  (* ---- 5. MathBits ---- *)
  fun testMathBits () =
    let
      val bigR = IntInf.+ (zpow2 100, z 12345)
      val bigSq = IntInf.* (bigR, bigR)
    in
      (* digits, fromDigits, binary, sumDigits *)
      Expect.that ("digits-0", MathBits.digits (z 0, z 10) = []);
      Expect.that ("digits-neg-255-16", MathBits.digits (z ~255, z 16) = [z 15, z 15]);
      Expect.eq IntInf.toString ("fromDigits-roundtrip", bigR,
        fn () => MathBits.fromDigits (MathBits.digits (bigR, z 1000), z 1000));
      Expect.eq IntInf.toString ("fromDigits-empty", z 0, fn () => MathBits.fromDigits ([], z 10));
      expectMathError ("digits-bad-base", MathError.Domain, fn () => MathBits.digits (z 10, z 1));
      expectMathError ("fromDigits-bad-base", MathError.Domain, fn () => MathBits.fromDigits ([z 1], z 0));

      (* against a digit at a time, about every length the halving splits *)
      List.app
        (fn base =>
          let
            fun slowly (y, acc) =
              if y = z 0 then acc
              else slowly (IntInf.quot (y, base), IntInf.rem (y, base) :: acc)
            fun value ds = List.foldl (fn (d, acc) => IntInf.+ (IntInf.* (acc, base), d)) (z 0) ds
            fun check (e, x) =
              let
                val ds = slowly (x, [])
                val label = IntInf.toString base ^ "^" ^ Int.toString e
              in
                Expect.that ("digits-" ^ label, MathBits.digits (x, base) = ds);
                Expect.eq IntInf.toString ("fromDigits-" ^ label, x, fn () => MathBits.fromDigits (ds, base))
              end
            fun powers (e, p) =
              if e > 18 then ()
              else
                (check (e, IntInf.- (p, z 1)); check (e, p); check (e, IntInf.+ (p, z 1));
                 powers (e + 1, IntInf.* (p, base)))
            (* digits outside the base, and zeros in front *)
            val odd = List.tabulate (37, fn i => z ((i * 7919) mod 101 - 50))
          in
            powers (0, z 1);
            Expect.eq IntInf.toString ("fromDigits-any", value odd, fn () => MathBits.fromDigits (odd, base));
            Expect.eq IntInf.toString ("fromDigits-zeros", z 7,
              fn () => MathBits.fromDigits ([z 0, z 0, z 0, z 0, z 7], base))
          end)
        [z 2, z 3, z 10, z 1000, zpow2 31, IntInf.+ (zpow2 64, z 13)];

      (* a long number: its digits are not each a division of all of it *)
      let
        val long = IntInf.- (zpow2 100000, z 1)
      in
        Expect.eq IntInf.toString ("digits-long", long,
          fn () => MathBits.fromDigits (MathBits.digits (long, z 10), z 10));
        Expect.eq Int.toString ("binary-long", 100000, fn () => List.foldl op+ 0 (MathBits.binary long));
        Expect.eq Int.toString ("hamming-long", 100000, fn () => MathBits.hammingWeight long);
        Expect.eq Int.toString ("bitLen-long", 100000, fn () => MathBits.bitLength long)
      end;

      Expect.that ("binary-0", MathBits.binary (z 0) = []);
      Expect.that ("binary-13", MathBits.binary (z 13) = [1, 1, 0, 1]);
      Expect.that ("binary-neg13", MathBits.binary (z ~13) = [1, 1, 0, 1]);
      Expect.eq IntInf.toString ("sumDigits-999", z 27, fn () => MathBits.sumDigits (z 999, z 10));
      Expect.eq IntInf.toString ("sumDigits-neg255-16", z 30, fn () => MathBits.sumDigits (z ~255, z 16));
      expectMathError ("sumDigits-bad-base", MathError.Domain, fn () => MathBits.sumDigits (z 5, z 1));

      (* hammingWeight, bitLength *)
      Expect.eq Int.toString ("hamming-0", 0, fn () => MathBits.hammingWeight (z 0));
      Expect.eq Int.toString ("hamming-neg1", 1, fn () => MathBits.hammingWeight (z ~1));
      Expect.eq Int.toString ("hamming-2p100-1", 100, fn () => MathBits.hammingWeight (IntInf.- (zpow2 100, z 1)));
      Expect.eq Int.toString ("hamming-2p100+7", 4, fn () => MathBits.hammingWeight (IntInf.+ (zpow2 100, z 7)));

      Expect.eq Int.toString ("bitLen-0", 0, fn () => MathBits.bitLength (z 0));
      Expect.eq Int.toString ("bitLen-1", 1, fn () => MathBits.bitLength (z 1));
      Expect.eq Int.toString ("bitLen-neg1", 1, fn () => MathBits.bitLength (z ~1));
      Expect.eq Int.toString ("bitLen-7", 3, fn () => MathBits.bitLength (z 7));
      Expect.eq Int.toString ("bitLen-8", 4, fn () => MathBits.bitLength (z 8));
      Expect.eq Int.toString ("bitLen-2p100", 101, fn () => MathBits.bitLength (zpow2 100));
      List.app
        (fn e =>
          (Expect.eq Int.toString ("bitLen-2p" ^ Int.toString e, e + 1, fn () => MathBits.bitLength (zpow2 e));
           Expect.eq Int.toString ("bitLen-neg-2p-1", e, fn () => MathBits.bitLength (IntInf.- (z 1, zpow2 e)));
           Expect.eq Int.toString ("hamming-2p-1", e, fn () => MathBits.hammingWeight (IntInf.- (zpow2 e, z 1)));
           Expect.eq Int.toString ("hamming-2p", 1, fn () => MathBits.hammingWeight (zpow2 e))))
        [1, 7, 8, 15, 16, 29, 30, 31, 32, 60, 61, 62, 63, 64, 65, 127, 128];
      Expect.eq Int.toString ("hamming-hex", 32,
        fn () => MathBits.hammingWeight (valOf (StringCvt.scanString (IntInf.scan StringCvt.HEX) "123456789ABCDEF0")));

      (* bitTest, bitSet, bitClear, bitFlip, bitNeg, bitNegImply *)
      Expect.that ("bitTest-5",
        MathBits.bitTest (z 5, 0) andalso not (MathBits.bitTest (z 5, 1)) andalso MathBits.bitTest (z 5, 2));
      Expect.that ("bitTest-neg5-twos-comp",
        MathBits.bitTest (z ~5, 0) andalso MathBits.bitTest (z ~5, 1)
        andalso not (MathBits.bitTest (z ~5, 2)) andalso MathBits.bitTest (z ~5, 100));
      Expect.eq IntInf.toString ("bitSet-100", zpow2 100, fn () => MathBits.bitSet (z 0, 100));
      Expect.eq IntInf.toString ("bitClear-100", z 0, fn () => MathBits.bitClear (zpow2 100, 100));
      Expect.eq IntInf.toString ("bitFlip-roundtrip", z 42, fn () => MathBits.bitFlip (MathBits.bitFlip (z 42, 7), 7));
      Expect.eq IntInf.toString ("bitNeg-NONE", z ~6, fn () => MathBits.bitNeg (z 5, NONE));
      Expect.eq IntInf.toString ("bitNeg-SOME4", z 10, fn () => MathBits.bitNeg (z 5, SOME 4));
      Expect.eq IntInf.toString ("bitNeg-SOME0", z 0, fn () => MathBits.bitNeg (z 5, SOME 0));
      Expect.eq IntInf.toString ("bitNegImply", z 4, fn () => MathBits.bitNegImply (z 12, z 10));

      expectMathError ("bitTest-neg", MathError.Domain, fn () => MathBits.bitTest (z 1, ~1));
      expectMathError ("bitSet-neg", MathError.Domain, fn () => MathBits.bitSet (z 1, ~1));
      expectMathError ("bitClear-neg", MathError.Domain, fn () => MathBits.bitClear (z 1, ~1));
      expectMathError ("bitFlip-neg", MathError.Domain, fn () => MathBits.bitFlip (z 1, ~1));
      expectMathError ("bitNeg-neg-width", MathError.Domain, fn () => MathBits.bitNeg (z 1, SOME ~1));

      (* shift *)
      Expect.eq IntInf.toString ("shift-left", z 48, fn () => MathBits.shift (z 3, 4));
      Expect.eq IntInf.toString ("shift-zero", z 13, fn () => MathBits.shift (z 13, 0));
      Expect.eq IntInf.toString ("shift-right-pos", z 3, fn () => MathBits.shift (z 13, ~2));
      Expect.eq IntInf.toString ("shift-right-neg-trunc0", z ~3, fn () => MathBits.shift (z ~13, ~2));
      Expect.eq IntInf.toString ("shift-right-neg1", z 0, fn () => MathBits.shift (z ~1, ~5));

      (* valuation, valuationRat *)
      Expect.that ("val-0", MathBits.valuation (z 0, z 2) = NONE);
      Expect.that ("val-24-2", MathBits.valuation (z 24, z 2) = SOME (3, z 3));
      Expect.that ("val-neg24-2", MathBits.valuation (z ~24, z 2) = SOME (3, z ~3));
      Expect.that ("val-2p100*7",
        MathBits.valuation (IntInf.* (zpow2 100, z 7), z 2) = SOME (100, z 7));
      Expect.that ("val-8-neg2", MathBits.valuation (z 8, z ~2) = SOME (3, z ~1));
      expectMathError ("val-p1", MathError.Domain, fn () => MathBits.valuation (z 8, z 1));
      expectMathError ("val-p0", MathError.Domain, fn () => MathBits.valuation (z 8, z 0));
      expectMathError ("val-pneg1", MathError.Domain, fn () => MathBits.valuation (z 8, z ~1));

      Expect.that ("valRat-0", MathBits.valuationRat (R.zero, z 2) = NONE);
      Expect.that ("valRat-12/5-2", MathBits.valuationRat (q (12, 5), z 2) = SOME 2);
      Expect.that ("valRat-12/5-5", MathBits.valuationRat (q (12, 5), z 5) = SOME ~1);
      Expect.that ("valRat-neg27/16-3", MathBits.valuationRat (q (~27, 16), z 3) = SOME 3);
      expectMathError ("valRat-p1", MathError.Domain, fn () => MathBits.valuationRat (R.one, z 1));

      (* logInt, sqrtInt, sqrtnInt *)
      Expect.that ("logInt-1-2", MathBits.logInt (z 1, z 2) = (0, z 1));
      Expect.that ("logInt-15-2", MathBits.logInt (z 15, z 2) = (3, z 8));
      Expect.that ("logInt-1000-10", MathBits.logInt (z 1000, z 10) = (3, z 1000));
      Expect.that ("logInt-2p100-1",
        MathBits.logInt (IntInf.- (zpow2 100, z 1), z 2) = (99, zpow2 99));
      expectMathError ("logInt-x0", MathError.Domain, fn () => MathBits.logInt (z 0, z 2));
      expectMathError ("logInt-b1", MathError.Domain, fn () => MathBits.logInt (z 10, z 1));

      Expect.that ("sqrtInt-0", MathBits.sqrtInt (z 0) = (z 0, z 0));
      Expect.that ("sqrtInt-15", MathBits.sqrtInt (z 15) = (z 3, z 6));
      Expect.that ("sqrtInt-big", MathBits.sqrtInt (IntInf.+ (bigSq, z 999)) = (bigR, z 999));
      expectMathError ("sqrtInt-neg", MathError.Domain, fn () => MathBits.sqrtInt (z ~1));

      Expect.eq IntInf.toString ("sqrtnInt-0-3", z 0, fn () => MathBits.sqrtnInt (z 0, 3));
      Expect.eq IntInf.toString ("sqrtnInt-26-3", z 2, fn () => MathBits.sqrtnInt (z 26, 3));
      Expect.eq IntInf.toString ("sqrtnInt-27-3", z 3, fn () => MathBits.sqrtnInt (z 27, 3));
      Expect.eq IntInf.toString ("sqrtnInt-100-1", z 100, fn () => MathBits.sqrtnInt (z 100, 1));
      Expect.eq IntInf.toString ("sqrtnInt-7p13-1", z 6,
        fn () => MathBits.sqrtnInt (IntInf.- (IntInf.pow (z 7, 13), z 1), 13));
      Expect.eq IntInf.toString ("sqrtnInt-7p13", z 7,
        fn () => MathBits.sqrtnInt (IntInf.pow (z 7, 13), 13));
      expectMathError ("sqrtnInt-negx", MathError.Domain, fn () => MathBits.sqrtnInt (z ~1, 2));
      expectMathError ("sqrtnInt-n0", MathError.Domain, fn () => MathBits.sqrtnInt (z 10, 0));

      (* isSquare, isPower, isPolygonal *)
      Expect.that ("isSquare-neg", MathBits.isSquare (z ~4) = NONE);
      Expect.that ("isSquare-0", MathBits.isSquare (z 0) = SOME (z 0));
      Expect.that ("isSquare-144", MathBits.isSquare (z 144) = SOME (z 12));
      Expect.that ("isSquare-145", MathBits.isSquare (z 145) = NONE);
      Expect.that ("isSquare-big", MathBits.isSquare bigSq = SOME bigR);
      Expect.that ("isSquare-big+1", MathBits.isSquare (IntInf.+ (bigSq, z 1)) = NONE);

      Expect.that ("isPower-0-NONE", MathBits.isPower (z 0, NONE) = NONE);
      Expect.that ("isPower-1-NONE", MathBits.isPower (z 1, NONE) = NONE);
      Expect.that ("isPower-neg1-NONE", MathBits.isPower (z ~1, NONE) = NONE);
      Expect.that ("isPower-12-NONE", MathBits.isPower (z 12, NONE) = NONE);
      Expect.that ("isPower-64-NONE", MathBits.isPower (z 64, NONE) = SOME (6, z 2));
      Expect.that ("isPower-neg8-NONE", MathBits.isPower (z ~8, NONE) = SOME (3, z ~2));
      Expect.that ("isPower-neg16-NONE", MathBits.isPower (z ~16, NONE) = NONE);
      Expect.that ("isPower-3p40-NONE", MathBits.isPower (IntInf.pow (z 3, 40), NONE) = SOME (40, z 3));
      Expect.that ("isPower-64-SOME2", MathBits.isPower (z 64, SOME 2) = SOME (2, z 8));
      Expect.that ("isPower-64-SOME3", MathBits.isPower (z 64, SOME 3) = SOME (3, z 4));
      Expect.that ("isPower-neg8-SOME2", MathBits.isPower (z ~8, SOME 2) = NONE);
      Expect.that ("isPower-0-SOME3", MathBits.isPower (z 0, SOME 3) = SOME (3, z 0));
      Expect.that ("isPower-1-SOME4", MathBits.isPower (z 1, SOME 4) = SOME (4, z 1));
      Expect.that ("isPower-neg1-SOME3", MathBits.isPower (z ~1, SOME 3) = SOME (3, z ~1));
      expectMathError ("isPower-SOME1", MathError.Domain, fn () => MathBits.isPower (z 8, SOME 1));

      Expect.that ("isPolygonal-tri-0", MathBits.isPolygonal (z 0, z 3) = SOME (z 0));
      Expect.that ("isPolygonal-tri-1", MathBits.isPolygonal (z 1, z 3) = SOME (z 1));
      Expect.that ("isPolygonal-tri-6", MathBits.isPolygonal (z 6, z 3) = SOME (z 3));
      Expect.that ("isPolygonal-tri-5050", MathBits.isPolygonal (z 5050, z 3) = SOME (z 100));
      Expect.that ("isPolygonal-tri-7", MathBits.isPolygonal (z 7, z 3) = NONE);
      Expect.that ("isPolygonal-neg", MathBits.isPolygonal (z ~1, z 3) = NONE);
      Expect.that ("isPolygonal-sq-9", MathBits.isPolygonal (z 9, z 4) = SOME (z 3));
      Expect.that ("isPolygonal-pent-12", MathBits.isPolygonal (z 12, z 5) = SOME (z 3));
      Expect.that ("isPolygonal-hex-15", MathBits.isPolygonal (z 15, z 6) = SOME (z 3));
      expectMathError ("isPolygonal-s2", MathError.Domain, fn () => MathBits.isPolygonal (z 1, z 2))
    end

  (* ---- 6. MathData ---- *)
  fun testMathData () =
    let
      val bdg = MathBudget.default
      val missingCfg : MathData.config = {
        dataDir = SOME "/tmp/nonexistent_rune_pari_data_dir_0000",
        budget = bdg
      }
      val smallByteBdg : MathBudget.t = {
        maxBits = 65536,
        maxDegree = 256,
        maxMatrixDim = 128,
        maxSeriesTerms = 256,
        maxIters = 1000,
        maxFactorWork = 1000,
        maxDataBytes = 12
      }
      fun repeatStr (s : string, k : int) : string =
        String.concat (List.tabulate (k, fn _ => s))
      val depthBomb = repeatStr ("[", 300) ^ "1" ^ repeatStr ("]", 300)

      val ellFixture = "[\"11a1\", [0, -1, 1, -10, -20], [[5, 5], [16, -61]], 1]"
      val ellExpected =
        MathData.DVec (Vector.fromList [
          MathData.DStr "11a1",
          MathData.DVec (Vector.fromList [MathData.DInt (z 0), MathData.DInt (z ~1), MathData.DInt (z 1),
                                          MathData.DInt (z ~10), MathData.DInt (z ~20)]),
          MathData.DVec (Vector.fromList [
            MathData.DVec (Vector.fromList [MathData.DInt (z 5), MathData.DInt (z 5)]),
            MathData.DVec (Vector.fromList [MathData.DInt (z 16), MathData.DInt (z ~61)])
          ]),
          MathData.DInt (z 1)
        ])

      val seaFixture = "[2, 1, [[2, 0, -1], [1, -162000, 1488]], Vecsmall([1, -1])]"
      val seaExpected =
        MathData.DVec (Vector.fromList [
          MathData.DInt (z 2),
          MathData.DInt (z 1),
          MathData.DVec (Vector.fromList [
            MathData.DVec (Vector.fromList [MathData.DInt (z 2), MathData.DInt (z 0), MathData.DInt (z ~1)]),
            MathData.DVec (Vector.fromList [MathData.DInt (z 1), MathData.DInt (z ~162000), MathData.DInt (z 1488)])
          ]),
          MathData.DVecSmall (Vector.fromList [1, ~1])
        ])

      val galFixture = "[4, [x^4 - 2*x^2 + 9, 3, \"V4\"]]"
      val galPolyAst =
        MathData.DAdd (
          MathData.DSub (
            MathData.DPow (MathData.DVar "x", 4),
            MathData.DMul (MathData.DInt (z 2), MathData.DPow (MathData.DVar "x", 2))),
          MathData.DInt (z 9))
      val galExpected =
        MathData.DVec (Vector.fromList [
          MathData.DInt (z 4),
          MathData.DVec (Vector.fromList [galPolyAst, MathData.DInt (z 3), MathData.DStr "V4"])
        ])
    in
      (* package names and config resolution *)
      Expect.eq (fn s => s) ("pkg-elldata", "elldata", fn () => MathData.packageName MathData.EllData);
      Expect.eq (fn s => s) ("pkg-seadata", "seadata", fn () => MathData.packageName MathData.SeaData);
      Expect.eq (fn s => s) ("pkg-galdata", "galdata", fn () => MathData.packageName MathData.GalData);
      Expect.eq (fn s => s) ("pkg-galpol", "galpol", fn () => MathData.packageName MathData.GalPol);
      Expect.eq (fn s => s) ("pkg-nflistdata", "nflistdata", fn () => MathData.packageName MathData.NfListData);
      Expect.eq (fn s => s) ("pkg-nftables", "nftables", fn () => MathData.packageName MathData.NfTables);

      Expect.that ("resolveDataDir-explicit",
        MathData.resolveDataDir missingCfg = SOME "/tmp/nonexistent_rune_pari_data_dir_0000");
      Expect.that ("hasPackage-missing", not (MathData.hasPackage (missingCfg, MathData.EllData)));

      (* Primitive GP literals *)
      Expect.equal (datumEq, datumShow) ("parse-DInt",
        MathData.DInt (zs "-123456789012345678901234567890"),
        fn () => MathData.parseDatum (bdg, "-123456789012345678901234567890"));
      Expect.equal (datumEq, datumShow) ("parse-DRat",
        MathData.DRat (q (~7, 11)),
        fn () => MathData.parseDatum (bdg, "-7/11"));
      Expect.equal (datumEq, datumShow) ("parse-DStr-esc",
        MathData.DStr "a\nb\tc\"\\",
        fn () => MathData.parseDatum (bdg, "\"a\\nb\\tc\\\"\\\\\""));
      Expect.equal (datumEq, datumShow) ("parse-DVec-empty",
        MathData.DVec (Vector.fromList []),
        fn () => MathData.parseDatum (bdg, "[]"));
      Expect.equal (datumEq, datumShow) ("parse-DVecSmall-empty",
        MathData.DVecSmall (Vector.fromList []),
        fn () => MathData.parseDatum (bdg, "Vecsmall([])"));
      Expect.equal (datumEq, datumShow) ("parse-DVecSmall",
        MathData.DVecSmall (Vector.fromList [1, ~2, 300]),
        fn () => MathData.parseDatum (bdg, "Vecsmall([1, -2, 300])"));
      Expect.equal (datumEq, datumShow) ("parse-DVar",
        MathData.DVar "t_1",
        fn () => MathData.parseDatum (bdg, "t_1"));

      (* Arithmetic expressions, comments, trailing semicolon *)
      Expect.equal (datumEq, datumShow) ("parse-expr-semi",
        MathData.DAdd (
          MathData.DSub (MathData.DPow (MathData.DVar "x", 3),
                         MathData.DMul (MathData.DInt (z 2), MathData.DVar "x")),
          MathData.DInt (z 1)),
        fn () => MathData.parseDatum (bdg, "x^3 - 2*x + 1;"));
      Expect.equal (datumEq, datumShow) ("parse-neg-expr",
        MathData.DNeg (MathData.DAdd (MathData.DVar "x", MathData.DVar "y")),
        fn () => MathData.parseDatum (bdg, "-(x + y)"));
      Expect.equal (datumEq, datumShow) ("parse-neg-exp",
        MathData.DPow (MathData.DVar "x", ~2),
        fn () => MathData.parseDatum (bdg, "x^(-2)"));
      Expect.equal (datumEq, datumShow) ("parse-comments",
        MathData.DVec (Vector.fromList [MathData.DInt (z 1), MathData.DInt (z 2)]),
        fn () => MathData.parseDatum (bdg, "\\\\ header comment\n[1, /* inline */ 2] \\\\ tail\n"));

      (* Embedded PARI elldata / seadata / galpol fixtures *)
      Expect.equal (datumEq, datumShow) ("parse-elldata-fixture", ellExpected,
        fn () => MathData.parseDatum (bdg, ellFixture));
      Expect.equal (datumEq, datumShow) ("parse-seadata-fixture", seaExpected,
        fn () => MathData.parseDatum (bdg, seaFixture));
      Expect.equal (datumEq, datumShow) ("parse-galpol-fixture", galExpected,
        fn () => MathData.parseDatum (bdg, galFixture));

      (* Budget, depth-bomb, syntax, div-by-zero, and missing package errors *)
      expectMathError ("parse-byte-budget", MathError.Budget,
        fn () => MathData.parseDatum (smallByteBdg, "[1, 2, 3, 4, 5]"));
      expectMathError ("parse-depth-bomb", MathError.Budget,
        fn () => MathData.parseDatum (bdg, depthBomb));
      expectMathError ("parse-empty", MathError.Domain,
        fn () => MathData.parseDatum (bdg, "   \\\\ comment only\n"));
      expectMathError ("parse-unclosed-str", MathError.Domain,
        fn () => MathData.parseDatum (bdg, "\"unterminated"));
      expectMathError ("parse-unclosed-comment", MathError.Domain,
        fn () => MathData.parseDatum (bdg, "/* unclosed"));
      expectMathError ("parse-trailing", MathError.Domain,
        fn () => MathData.parseDatum (bdg, "1 2"));
      expectMathError ("parse-div0", MathError.DivByZero,
        fn () => MathData.parseDatum (bdg, "1/0"));

      expectMathError ("loadPackageFile-missing", MathError.DataMissing,
        fn () => MathData.loadPackageFile (missingCfg, MathData.EllData, "ell0"));
      expectMathError ("loadPackageLines-missing", MathError.DataMissing,
        fn () => MathData.loadPackageLines (missingCfg, MathData.SeaData, "sea2"));
      expectMathError ("loadPackageFile-galpol-missing", MathError.DataMissing,
        fn () => MathData.loadPackageFile (missingCfg, MathData.GalPol, "4/gp1"))
    end

  val tests =
    Test.describe "math/algebra/core"
      [Test.it "math-error" testMathError,
       Test.it "math-budget" testMathBudget,
       Test.it "math-alg-int-rat-gf2" testIntAndRatAndGf2,
       Test.it "math-alg-prime-field" testPrimeFieldFn,
       Test.it "ring-ctx" testRingCtx,
       Test.it "math-bits" testMathBits,
       Test.it "math-data" testMathData]
end

structure AlgebraCoreTestMain =
  Main (struct val name = "math/algebra/core" val tests = AlgebraCoreTest.tests end)
val () = AlgebraCoreTestMain.main ()
