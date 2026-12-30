(* libraries: test/unit rational random collections math/algebra *)
(* M3 / P0.M3-P0.M4 black-box acceptance tests for lib/math/algebra core modules:
   MathError (including rand_mode, decision, verified), MathBudget,
   MathAlg (IntRing, RatField, Gf2Field, MathPrimeFieldFn),
   RingCtx v2 (contexts, caps, adapters, group/module/algebra_ctx, polyQuotientRing),
   MathMap (maps, homs, isos, diagrammatic composition), and MathBits. *)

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
      Expect.that ("rigor-distinct", MathError.Certified <> MathError.Heuristic);

      (* P0.M3 rand_mode, decision, verified *)
      let
        val lv : MathError.rand_mode = MathError.LasVegas
        val mc : MathError.rand_mode = MathError.MonteCarlo {errorBound = q (1, 1000000)}
        val decOk : (IntInf.int, IntInf.int list) MathError.decision = MathError.Decided (z 42)
        val decUn : (IntInf.int, IntInf.int list) MathError.decision =
          MathError.Undetermined {reason = "step budget reached", partial = [z 2, z 3]}
        val vProv : IntInf.int MathError.verified = {value = z 101, provenance = MathError.Proven}
        val vProb : IntInf.int MathError.verified = {value = z 101, provenance = MathError.Probable}
      in
        Expect.that ("rand_mode-lasvegas",
          case lv of MathError.LasVegas => true | MathError.MonteCarlo _ => false);
        Expect.that ("rand_mode-montecarlo",
          case mc of
            MathError.MonteCarlo {errorBound} => R.compare (errorBound, q (1, 1000000)) = EQUAL
          | MathError.LasVegas => false);
        Expect.that ("decision-decided",
          case decOk of
            MathError.Decided n => n = z 42
          | MathError.Undetermined _ => false);
        Expect.that ("decision-undetermined",
          case decUn of
            MathError.Decided _ => false
          | MathError.Undetermined {reason, partial} =>
              reason = "step budget reached" andalso partial = [z 2, z 3]);
        Expect.that ("verified-proven",
          #value vProv = z 101 andalso #provenance vProv = MathError.Proven);
        Expect.that ("verified-probable",
          #value vProb = z 101 andalso #provenance vProb = MathError.Probable)
      end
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
  structure PF2 = MathPrimeFieldFn (val modulus = IntInf.fromInt 2)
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
      Expect.eq IntInf.toString ("Z.pow-0-big", z 0, fn () => Z.pow (z 0, zpow2 100));
      Expect.eq IntInf.toString ("Z.pow-1-big", z 1, fn () => Z.pow (z 1, zpow2 100));
      Expect.eq IntInf.toString ("Z.pow-neg1-even", z 1, fn () => Z.pow (z ~1, zpow2 100));
      Expect.eq IntInf.toString ("Z.pow-neg1-odd", z ~1, fn () => Z.pow (z ~1, IntInf.+ (zpow2 100, z 1)));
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
      Expect.equal (Q.equal, Q.toString) ("Q.pow-0-0", Q.one, fn () => Q.pow (Q.zero, z 0));
      Expect.equal (Q.equal, Q.toString) ("Q.pow-0-big", Q.zero, fn () => Q.pow (Q.zero, z 1000));
      Expect.equal (Q.equal, Q.toString) ("Q.pow-neg1-odd", q (~1, 1), fn () => Q.pow (q (~1, 1), z 1001));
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

      (* Unreduced IntInf inputs to MathPrimeFieldFn (transparent where type t = IntInf.int) *)
      let
        val un5 = PF5.unitNormal (z 5)
        val un7 = PF5.unitNormal (z 7)
        val ge = PF5.gcdExt (z 5, z 7)
      in
        Expect.that ("PF2.ops",
          PF2.primRoot = z 1
          andalso PF2.isZero (PF2.add (z 1, z 1))
          andalso PF2.isOne (PF2.inv (z 3)));
        Expect.that ("PF5.unreduced-eq-cmp",
          PF5.equal (z 0, z 5)
          andalso PF5.equal (z ~3, z 7)
          andalso PF5.compare (z 5, z 0) = EQUAL
          andalso PF5.compare (z ~1, z 4) = EQUAL
          andalso PF5.isZero (z 5)
          andalso PF5.isZero (z ~10)
          andalso PF5.isOne (z 6)
          andalso PF5.isOne (z ~4));
        Expect.eq (fn s => s) ("PF5.unreduced-toString-5", "0", fn () => PF5.toString (z 5));
        Expect.eq (fn s => s) ("PF5.unreduced-toString-7", "2", fn () => PF5.toString (z 7));
        Expect.eq IntInf.toString ("PF5.unreduced-add", z 0, fn () => PF5.add (z 7, z 8));
        Expect.eq IntInf.toString ("PF5.unreduced-add-neg", z 2, fn () => PF5.add (z ~1, z ~2));
        Expect.eq IntInf.toString ("PF5.unreduced-sub", z 3, fn () => PF5.sub (z ~10, z 2));
        Expect.eq IntInf.toString ("PF5.unreduced-neg-5", z 0, fn () => PF5.neg (z 5));
        Expect.eq IntInf.toString ("PF5.unreduced-neg-12", z 3, fn () => PF5.neg (z 12));
        Expect.eq IntInf.toString ("PF5.unreduced-mul", z 4, fn () => PF5.mul (z ~3, z 7));
        Expect.that ("PF5.unreduced-invOpt-5", PF5.invOpt (z 5) = NONE);
        Expect.that ("PF5.unreduced-invOpt-7", PF5.invOpt (z 7) = SOME (z 3));
        Expect.that ("PF5.unreduced-exactDiv-5", PF5.exactDiv (z 1, z 5) = NONE);
        Expect.that ("PF5.unreduced-exactDiv-7", PF5.exactDiv (z 6, z 7) = SOME (z 3));
        Expect.that ("PF5.unreduced-unitNormal-5",
          #unitPart un5 = z 1 andalso #canonical un5 = z 0);
        Expect.that ("PF5.unreduced-unitNormal-7",
          #unitPart un7 = z 2 andalso #canonical un7 = z 1);
        Expect.eq IntInf.toString ("PF5.unreduced-gcd-0", z 0, fn () => PF5.gcd (z 5, z 10));
        Expect.eq IntInf.toString ("PF5.unreduced-gcd-1", z 1, fn () => PF5.gcd (z 5, z 7));
        Expect.that ("PF5.unreduced-gcdExt",
          #g ge = z 1 andalso #u ge = z 0 andalso #v ge = z 3);
        Expect.eq IntInf.toString ("PF5.unreduced-lcm-0", z 0, fn () => PF5.lcm (z 5, z 7));
        expectMathError ("PF5.unreduced-inv-5", MathError.DivByZero, fn () => PF5.inv (z 5))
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

      (* polyQuotientRing name regression (must display modulus, not /(0)) *)
      Expect.eq (fn s => s) ("F5[x]/(x^2+2)-name", "F_5[x]/(x^2 + 2)", fn () => #name qF5);
      Expect.eq (fn s => s) ("Q[s]/(s^2-2)-name", "Q[s]/(s^2 + -2)", fn () => #name qSqrt2);
      Expect.that ("F5[x]/(x^2+2)-inv-const",
        case #invOpt qF5 (Vector.fromList [PF5.fromInt (z 3)]) of
          SOME v => #equal qF5 (v, Vector.fromList [PF5.fromInt (z 2)])
        | NONE => false);

      (* polyQuotientRing domain errors *)
      expectMathError ("polyQuotientRing-empty", MathError.Domain,
        fn () => RingCtx.polyQuotientRing qField (Vector.fromList [], "x"));
      expectMathError ("polyQuotientRing-const", MathError.Domain,
        fn () => RingCtx.polyQuotientRing qField (Vector.fromList [q (5, 1)], "x"));
      expectMathError ("polyQuotientRing-padded-const", MathError.Domain,
        fn () => RingCtx.polyQuotientRing qField (Vector.fromList [q (5, 1), R.zero, R.zero], "x"));

      (* ---- RingCtx v2: ratOrderedFieldCtx, caps, adapters, group/module/algebra_ctx ---- *)
      let
        val qOrd = RingCtx.ratOrderedFieldCtx
        val zDom = RingCtx.euclideanToDomain zEuc
        val zAlg = RingCtx.ringToAlgebra zRing
        val defCaps = RingCtx.defaultCaps zRing
        val qCaps = RingCtx.fieldCaps qField
        val f2Caps = RingCtx.finiteFieldCaps f2Ctx
        val f5_2 = FiniteField.init (z 5, 2)
        val f5_2Caps = RingCtx.finiteFieldCaps (FiniteField.finiteFieldCtx f5_2)

        (* Custom rank-2 free Z-module_ctx *)
        val z2Mod : (IntInf.int, IntInf.int * IntInf.int) RingCtx.module_ctx = {
          name = "Z^2",
          ring = zRing,
          zero = (z 0, z 0),
          isZero = fn (a, b) => a = z 0 andalso b = z 0,
          equal = fn (u, v) => u = v,
          compare = fn ((a1, b1), (a2, b2)) =>
            (case IntInf.compare (a1, a2) of EQUAL => IntInf.compare (b1, b2) | ord => ord),
          toString = fn (a, b) => "(" ^ IntInf.toString a ^ ", " ^ IntInf.toString b ^ ")",
          add = fn ((a1, b1), (a2, b2)) => (IntInf.+ (a1, a2), IntInf.+ (b1, b2)),
          sub = fn ((a1, b1), (a2, b2)) => (IntInf.- (a1, a2), IntInf.- (b1, b2)),
          neg = fn (a, b) => (IntInf.~ a, IntInf.~ b),
          scale = fn (c, (a, b)) => (IntInf.* (c, a), IntInf.* (c, b)),
          isFree = true,
          rankOpt = SOME 2
        }

        (* Custom non-commutative 2x2 integer matrix algebra_ctx *)
        type mat2 = IntInf.int * IntInf.int * IntInf.int * IntInf.int
        val m2Mod : (IntInf.int, mat2) RingCtx.module_ctx = {
          name = "M_2(Z)",
          ring = zRing,
          zero = (z 0, z 0, z 0, z 0),
          isZero = fn (a, b, c, d) => a = z 0 andalso b = z 0 andalso c = z 0 andalso d = z 0,
          equal = fn (x, y) => x = y,
          compare = fn ((a1, b1, c1, d1), (a2, b2, c2, d2)) =>
            (case IntInf.compare (a1, a2) of
               EQUAL =>
                 (case IntInf.compare (b1, b2) of
                    EQUAL =>
                      (case IntInf.compare (c1, c2) of
                         EQUAL => IntInf.compare (d1, d2)
                       | ord => ord)
                  | ord => ord)
             | ord => ord),
          toString = fn (a, b, c, d) =>
            "[[" ^ IntInf.toString a ^ "," ^ IntInf.toString b ^ "],["
            ^ IntInf.toString c ^ "," ^ IntInf.toString d ^ "]]",
          add = fn ((a1, b1, c1, d1), (a2, b2, c2, d2)) =>
            (IntInf.+ (a1, a2), IntInf.+ (b1, b2), IntInf.+ (c1, c2), IntInf.+ (d1, d2)),
          sub = fn ((a1, b1, c1, d1), (a2, b2, c2, d2)) =>
            (IntInf.- (a1, a2), IntInf.- (b1, b2), IntInf.- (c1, c2), IntInf.- (d1, d2)),
          neg = fn (a, b, c, d) => (IntInf.~ a, IntInf.~ b, IntInf.~ c, IntInf.~ d),
          scale = fn (k, (a, b, c, d)) => (IntInf.* (k, a), IntInf.* (k, b), IntInf.* (k, c), IntInf.* (k, d)),
          isFree = true,
          rankOpt = SOME 4
        }
        val m2Alg : (IntInf.int, mat2) RingCtx.algebra_ctx = {
          moduleCtx = m2Mod,
          oneOpt = SOME (z 1, z 0, z 0, z 1),
          mul = fn ((a1, b1, c1, d1), (a2, b2, c2, d2)) =>
            (IntInf.+ (IntInf.* (a1, a2), IntInf.* (b1, c2)),
             IntInf.+ (IntInf.* (a1, b2), IntInf.* (b1, d2)),
             IntInf.+ (IntInf.* (c1, a2), IntInf.* (d1, c2)),
             IntInf.+ (IntInf.* (c1, b2), IntInf.* (d1, d2))),
          isAssociative = true,
          isCommutative = false,
          dimOpt = SOME 4
        }

        (* Custom additive group_ctx Z/5Z *)
        val g5Ctx : IntInf.int RingCtx.group_ctx = {
          name = "C_5",
          isAbelian = true,
          identity = z 0,
          isIdentity = fn x => IntInf.mod (x, z 5) = z 0,
          equal = fn (a, b) => IntInf.mod (a, z 5) = IntInf.mod (b, z 5),
          compare = fn (a, b) => IntInf.compare (IntInf.mod (a, z 5), IntInf.mod (b, z 5)),
          toString = fn a => IntInf.toString (IntInf.mod (a, z 5)),
          mul = fn (a, b) => IntInf.mod (IntInf.+ (a, b), z 5),
          inv = fn a => IntInf.mod (IntInf.~ a, z 5),
          pow = fn (a, k) => IntInf.mod (IntInf.* (a, k), z 5),
          orderOpt = SOME (z 5),
          randomOpt = SOME (fn rng =>
            let val (k, rng') = Random.int (0, 4) rng
            in (z k, rng') end)
        }
      in
        (* ratOrderedFieldCtx *)
        Expect.eq Int.toString ("ratOrdered-sign-neg", ~1, fn () => #sign qOrd (q (~7, 3)));
        Expect.eq Int.toString ("ratOrdered-sign-0", 0, fn () => #sign qOrd R.zero);
        Expect.eq Int.toString ("ratOrdered-sign-pos", 1, fn () => #sign qOrd (q (7, 3)));
        Expect.equal (Q.equal, R.toString) ("ratOrdered-abs", q (7, 3), fn () => #abs qOrd (q (~7, 3)));
        Expect.equal (Q.equal, R.toString) ("ratOrdered-field-inv", q (~3, 7),
          fn () => #inv (#field qOrd) (q (~7, 3)));

        (* euclideanToDomain *)
        Expect.that ("euclideanToDomain-ring", #name (#ring zDom) = "Z");
        Expect.that ("euclideanToDomain-exactDiv",
          #exactDiv zDom (z ~24, z 6) = SOME (z ~4)
          andalso #exactDiv zDom (z 25, z 6) = NONE
          andalso #exactDiv zDom (z 5, z 0) = NONE);
        Expect.that ("euclideanToDomain-unitNormal",
          let val {unitPart, canonical} = #unitNormal zDom (z ~18)
          in unitPart = z ~1 andalso canonical = z 18 end);

        (* ringToAlgebra *)
        Expect.that ("ringToAlgebra-meta",
          #name (#moduleCtx zAlg) = "Z"
          andalso #isFree (#moduleCtx zAlg)
          andalso #rankOpt (#moduleCtx zAlg) = SOME 1
          andalso #dimOpt zAlg = SOME 1
          andalso #isAssociative zAlg
          andalso #isCommutative zAlg
          andalso #oneOpt zAlg = SOME (z 1));
        Expect.eq IntInf.toString ("ringToAlgebra-scale-mul", z ~42,
          fn () => #mul zAlg (#scale (#moduleCtx zAlg) (z 3, z ~2), z 7));

        (* defaultCaps *)
        Expect.that ("defaultCaps-conservative",
          not (#isField defCaps)
          andalso not (#isIntegralDomain defCaps)
          andalso not (#isUfd defCaps)
          andalso not (#isFinite defCaps)
          andalso #orderOpt defCaps = NONE
          andalso not (Option.isSome (#exactDivOpt defCaps))
          andalso not (Option.isSome (#gcdOpt defCaps))
          andalso not (Option.isSome (#factorOpt defCaps))
          andalso not (Option.isSome (#randomOpt defCaps)));

        (* fieldCaps *)
        Expect.that ("fieldCaps-flags",
          #isField qCaps andalso #isIntegralDomain qCaps andalso #isUfd qCaps
          andalso not (#isFinite qCaps) andalso #orderOpt qCaps = NONE
          andalso not (Option.isSome (#randomOpt qCaps)));
        (case #exactDivOpt qCaps of
           NONE => Expect.fail "fieldCaps missing exactDivOpt"
         | SOME ed =>
             Expect.that ("fieldCaps-exactDiv",
               ed (q (2, 3), q (4, 5)) = SOME (q (5, 6)) andalso ed (R.one, R.zero) = NONE));
        (case #gcdOpt qCaps of
           NONE => Expect.fail "fieldCaps missing gcdOpt"
         | SOME g =>
             Expect.that ("fieldCaps-gcd",
               Q.equal (g (R.zero, R.zero), R.zero) andalso Q.equal (g (q (3, 7), R.zero), R.one)));
        (case #factorOpt qCaps of
           NONE => Expect.fail "fieldCaps missing factorOpt"
         | SOME fac =>
             let val {unitPart, factors} = fac (q (~5, 3))
             in
               Expect.that ("fieldCaps-factor-nz", Q.equal (unitPart, q (~5, 3)) andalso List.null factors);
               expectMathError ("fieldCaps-factor-0", MathError.Domain, fn () => fac R.zero)
             end);

        (* finiteFieldCaps + uniform randomOpt *)
        Expect.that ("f2Caps-meta",
          #isField f2Caps andalso #isFinite f2Caps andalso #orderOpt f2Caps = SOME (z 2));
        (case #randomOpt f2Caps of
           NONE => Expect.fail "gf2 finiteFieldCaps missing randomOpt"
         | SOME draw =>
             let
               fun sample (0, rng, tCnt, fCnt) = (tCnt, fCnt)
                 | sample (n, rng, tCnt, fCnt) =
                     let val (b, rng') = draw rng
                     in sample (n - 1, rng', if b then tCnt + 1 else tCnt, if b then fCnt else fCnt + 1) end
               val (tc1, fc1) = sample (64, Random.fromSeed 0w42, 0, 0)
               val (tc2, fc2) = sample (64, Random.fromSeed 0w42, 0, 0)
             in
               Expect.that ("f2Caps-random-deterministic-and-covers",
                 tc1 = tc2 andalso fc1 = fc2 andalso tc1 > 0 andalso fc1 > 0)
             end);
        Expect.that ("f5_2Caps-meta",
          #isField f5_2Caps andalso #isFinite f5_2Caps andalso #orderOpt f5_2Caps = SOME (z 25));
        (case #randomOpt f5_2Caps of
           NONE => Expect.fail "F_25 finiteFieldCaps missing randomOpt"
         | SOME draw =>
             let
               fun insertUniq (x, xs) = if List.exists (fn y => y = x) xs then xs else x :: xs
               fun sample (0, rng, acc) = acc
                 | sample (n, rng, acc) =
                     let val (e, rng') = draw rng
                     in sample (n - 1, rng', insertUniq (e, acc)) end
               val uniq1 = sample (120, Random.fromSeed 0w12345, [])
               val uniq2 = sample (120, Random.fromSeed 0w12345, [])
             in
               Expect.that ("f5_2Caps-random-uniform-and-deterministic",
                 uniq1 = uniq2 andalso List.length uniq1 >= 18 andalso List.length uniq1 <= 25)
             end);

        (* group_ctx *)
        Expect.that ("group_ctx-C5",
          #isAbelian g5Ctx
          andalso #orderOpt g5Ctx = SOME (z 5)
          andalso #isIdentity g5Ctx (#mul g5Ctx (z 3, #inv g5Ctx (z 3)))
          andalso #equal g5Ctx (#pow g5Ctx (z 2, z 4), z 3)
          andalso #equal g5Ctx (#pow g5Ctx (z 2, z ~1), z 3));
        (case #randomOpt g5Ctx of
           NONE => Expect.fail "g5Ctx missing randomOpt"
         | SOME draw =>
             let val (x, _) = draw (Random.fromSeed 0w7)
             in Expect.that ("group_ctx-C5-random", x >= z 0 andalso x < z 5) end);

        (* module_ctx *)
        let
          val u = (z 2, z ~3)
          val v = (z ~5, z 4)
        in
          Expect.that ("module_ctx-Z2-laws",
            #isFree z2Mod andalso #rankOpt z2Mod = SOME 2
            andalso #equal z2Mod (#scale z2Mod (z 1, u), u)
            andalso #equal z2Mod (#scale z2Mod (z 3, #add z2Mod (u, v)),
                                  #add z2Mod (#scale z2Mod (z 3, u), #scale z2Mod (z 3, v)))
            andalso #equal z2Mod (#scale z2Mod (z 5, u),
                                  #add z2Mod (#scale z2Mod (z 2, u), #scale z2Mod (z 3, u)))
            andalso #isZero z2Mod (#add z2Mod (u, #neg z2Mod u)))
        end;

        (* algebra_ctx *)
        let
          val e12 : mat2 = (z 0, z 1, z 0, z 0)
          val e21 : mat2 = (z 0, z 0, z 1, z 0)
          val id2 = Option.valOf (#oneOpt m2Alg)
        in
          Expect.that ("algebra_ctx-M2-laws",
            #isAssociative m2Alg andalso not (#isCommutative m2Alg)
            andalso #dimOpt m2Alg = SOME 4
            andalso #equal (#moduleCtx m2Alg) (#mul m2Alg (id2, e12), e12)
            andalso not (#equal (#moduleCtx m2Alg) (#mul m2Alg (e12, e21), #mul m2Alg (e21, e12))))
        end
      end
    end

  (* ---- 4b. MathMap ---- *)
  fun testMathMap () =
    let
      (* Non-commuting affine maps on Z to prove diagrammatic order x |-> g(f(x)) *)
      val mAdd1 : (IntInf.int, IntInf.int) MathMap.map =
        MathMap.totalMap {
          domainName = "Z",
          codomainName = "Z",
          apply = fn x => IntInf.+ (x, z 1),
          preimageOpt = SOME (fn y => SOME (IntInf.- (y, z 1)))
        }
      val mMul2 : (IntInf.int, IntInf.int) MathMap.map =
        MathMap.totalMap {
          domainName = "Z",
          codomainName = "Z",
          apply = fn x => IntInf.* (x, z 2),
          preimageOpt = SOME (fn y => if IntInf.rem (y, z 2) = z 0 then SOME (IntInf.quot (y, z 2)) else NONE)
        }
      val mNoPre : (IntInf.int, IntInf.int) MathMap.map =
        MathMap.totalMap {
          domainName = "Z",
          codomainName = "Z",
          apply = fn x => IntInf.* (x, x),
          preimageOpt = NONE
        }
      val mPosHalf : (IntInf.int, IntInf.int) MathMap.map =
        MathMap.partialMap {
          domainName = "2Z>=0",
          codomainName = "Z>=0",
          applyOpt = fn x =>
            if x >= z 0 andalso IntInf.rem (x, z 2) = z 0 then SOME (IntInf.quot (x, z 2))
            else NONE,
          preimageOpt = SOME (fn y => if y >= z 0 then SOME (IntInf.* (y, z 2)) else NONE)
        }
      val mComp12 = MathMap.composeMap (mAdd1, mMul2) (* x |-> 2 * (x + 1) *)
      val mComp21 = MathMap.composeMap (mMul2, mAdd1) (* x |-> 2 * x + 1 *)
      val mId = MathMap.identityMap "Z"

      (* Homomorphisms: Z -> Z/6Z (mod 6) and Z/6Z -> Z/3Z (mod 3) *)
      val hMod6 : (IntInf.int, IntInf.int) MathMap.hom =
        MathMap.makeHom {
          kind = MathMap.RingHom,
          map = MathMap.totalMap {
            domainName = "Z",
            codomainName = "Z/6Z",
            apply = fn x => IntInf.mod (x, z 6),
            preimageOpt = SOME (fn y => if y >= z 0 andalso y < z 6 then SOME y else NONE)
          },
          isInjectiveOpt = SOME false,
          isSurjectiveOpt = SOME true,
          kernelGensOpt = SOME [z 6],
          imageGensOpt = SOME [z 1]
        }
      val hMod3 : (IntInf.int, IntInf.int) MathMap.hom =
        MathMap.makeHom {
          kind = MathMap.RingHom,
          map = MathMap.totalMap {
            domainName = "Z/6Z",
            codomainName = "Z/3Z",
            apply = fn x => IntInf.mod (x, z 3),
            preimageOpt = SOME (fn y => if y >= z 0 andalso y < z 3 then SOME y else NONE)
          },
          isInjectiveOpt = SOME false,
          isSurjectiveOpt = SOME true,
          kernelGensOpt = SOME [z 3],
          imageGensOpt = SOME [z 1]
        }
      val hComp = MathMap.composeHom (hMod6, hMod3)

      (* Injective hom composition preserves injectivity and kernelGensOpt *)
      val hInc2 : (IntInf.int, IntInf.int) MathMap.hom =
        MathMap.makeHom {
          kind = MathMap.GroupHom,
          map = MathMap.totalMap {
            domainName = "Z",
            codomainName = "Z",
            apply = fn x => IntInf.* (z 2, x),
            preimageOpt = SOME (fn y => if IntInf.rem (y, z 2) = z 0 then SOME (IntInf.quot (y, z 2)) else NONE)
          },
          isInjectiveOpt = SOME true,
          isSurjectiveOpt = SOME false,
          kernelGensOpt = SOME [],
          imageGensOpt = SOME [z 2]
        }
      val hInc3 : (IntInf.int, IntInf.int) MathMap.hom =
        MathMap.makeHom {
          kind = MathMap.GroupHom,
          map = MathMap.totalMap {
            domainName = "Z",
            codomainName = "Z",
            apply = fn x => IntInf.* (z 3, x),
            preimageOpt = SOME (fn y => if IntInf.rem (y, z 3) = z 0 then SOME (IntInf.quot (y, z 3)) else NONE)
          },
          isInjectiveOpt = SOME true,
          isSurjectiveOpt = SOME false,
          kernelGensOpt = SOME [],
          imageGensOpt = SOME [z 3]
        }
      val hInc6 = MathMap.composeHom (hInc2, hInc3)

      (* Non-trivial isomorphisms on (Z/12Z, +): x |-> 5x mod 12 and x |-> 7x mod 12, plus Z/6Z <-> Z/2Z x Z/3Z *)
      val hTimes5 : (IntInf.int, IntInf.int) MathMap.hom =
        MathMap.makeHom {
          kind = MathMap.GroupHom,
          map = MathMap.totalMap {
            domainName = "Z/12Z",
            codomainName = "Z/12Z",
            apply = fn x => IntInf.mod (IntInf.* (z 5, x), z 12),
            preimageOpt = NONE
          },
          isInjectiveOpt = NONE,
          isSurjectiveOpt = NONE,
          kernelGensOpt = NONE,
          imageGensOpt = NONE
        }
      val hTimes7 : (IntInf.int, IntInf.int) MathMap.hom =
        MathMap.makeHom {
          kind = MathMap.GroupHom,
          map = MathMap.totalMap {
            domainName = "Z/12Z",
            codomainName = "Z/12Z",
            apply = fn x => IntInf.mod (IntInf.* (z 7, x), z 12),
            preimageOpt = NONE
          },
          isInjectiveOpt = NONE,
          isSurjectiveOpt = NONE,
          kernelGensOpt = NONE,
          imageGensOpt = NONE
        }
      val iso5 = MathMap.makeIso (hTimes5, hTimes5) (* 5*5 = 25 == 1 mod 12 *)
      val iso7 = MathMap.makeIso (hTimes7, hTimes7) (* 7*7 = 49 == 1 mod 12 *)
      val iso57 = MathMap.composeIso (iso5, iso7)   (* 5*7 = 35 == 11 mod 12 *)

      (* CRT isomorphism Z/6Z <-> Z/2Z x Z/3Z *)
      val crtFwd : (IntInf.int, IntInf.int * IntInf.int) MathMap.hom =
        MathMap.makeHom {
          kind = MathMap.RingHom,
          map = MathMap.totalMap {
            domainName = "Z/6Z",
            codomainName = "Z/2Z x Z/3Z",
            apply = fn x => (IntInf.mod (x, z 2), IntInf.mod (x, z 3)),
            preimageOpt = NONE
          },
          isInjectiveOpt = SOME true,
          isSurjectiveOpt = SOME true,
          kernelGensOpt = SOME [],
          imageGensOpt = SOME [(z 1, z 1)]
        }
      val crtBwd : (IntInf.int * IntInf.int, IntInf.int) MathMap.hom =
        MathMap.makeHom {
          kind = MathMap.RingHom,
          map = MathMap.totalMap {
            domainName = "Z/2Z x Z/3Z",
            codomainName = "Z/6Z",
            apply = fn (a, b) => IntInf.mod (IntInf.+ (IntInf.* (z 3, a), IntInf.* (z 4, b)), z 6),
            preimageOpt = NONE
          },
          isInjectiveOpt = SOME true,
          isSurjectiveOpt = SOME true,
          kernelGensOpt = SOME [],
          imageGensOpt = SOME [z 1]
        }
      val crtIso = MathMap.makeIso (crtFwd, crtBwd)
      val crtInv = MathMap.invertIso crtIso
      val z6Elems = [z 0, z 1, z 2, z 3, z 4, z 5]
      val z2x3Elems = [(z 0, z 0), (z 0, z 1), (z 0, z 2), (z 1, z 0), (z 1, z 1), (z 1, z 2)]
      val z12Elems = List.tabulate (12, z)

      (* Distinct hom_kind meet tests *)
      val idField = MathMap.identityHom (MathMap.FieldHom, "F")
      val idRing = MathMap.identityHom (MathMap.RingHom, "F")
      val idAlg = MathMap.identityHom (MathMap.AlgebraHom, "A")
      val idMod = MathMap.identityHom (MathMap.ModuleHom, "A")
      val idGrp = MathMap.identityHom (MathMap.GroupHom, "G")
      val idSch = MathMap.identityHom (MathMap.SchemeMap, "X")
      val idGen = MathMap.identityHom (MathMap.GeneralMap, "S")
    in
      (* totalMap, partialMap, identityMap, preimage *)
      Expect.eq IntInf.toString ("map-apply-add1", z 4, fn () => MathMap.apply (mAdd1, z 3));
      Expect.that ("map-preimage-mul2-even", MathMap.preimage (mMul2, z 10) = SOME (z 5));
      Expect.that ("map-preimage-mul2-odd", MathMap.preimage (mMul2, z 9) = NONE);
      expectMathError ("map-preimage-unsupported", MathError.Unsupported,
        fn () => MathMap.preimage (mNoPre, z 4));

      Expect.eq IntInf.toString ("partialMap-ok", z 3, fn () => MathMap.apply (mPosHalf, z 6));
      expectMathError ("partialMap-odd-domain", MathError.Domain, fn () => MathMap.apply (mPosHalf, z 5));
      expectMathError ("partialMap-neg-domain", MathError.Domain, fn () => MathMap.apply (mPosHalf, z ~4));
      Expect.that ("partialMap-preimage",
        MathMap.preimage (mPosHalf, z 3) = SOME (z 6)
        andalso MathMap.preimage (mPosHalf, z ~1) = NONE);

      Expect.eq IntInf.toString ("identityMap-apply", z 9, fn () => MathMap.apply (mId, z 9));
      Expect.that ("identityMap-preimage", MathMap.preimage (mId, z 9) = SOME (z 9));

      (* Diagrammatic composeMap order: composeMap(f, g)(x) = g(f(x)) *)
      Expect.eq IntInf.toString ("composeMap-diagrammatic-12", z 8, fn () => MathMap.apply (mComp12, z 3));
      Expect.eq IntInf.toString ("composeMap-diagrammatic-21", z 7, fn () => MathMap.apply (mComp21, z 3));
      Expect.that ("composeMap-preimage-ok", MathMap.preimage (mComp12, z 8) = SOME (z 3));
      Expect.that ("composeMap-preimage-none", MathMap.preimage (mComp12, z 7) = NONE);
      expectMathError ("composeMap-nopre-unsupported", MathError.Unsupported,
        fn () => MathMap.preimage (MathMap.composeMap (mAdd1, mNoPre), z 9));

      (* makeHom, applyHom, preimageHom, composeHom *)
      Expect.eq IntInf.toString ("hom-apply-mod6", z 5, fn () => MathMap.applyHom (hMod6, z 11));
      Expect.eq IntInf.toString ("composeHom-mod6-mod3", z 2, fn () => MathMap.applyHom (hComp, z 11));
      Expect.that ("composeHom-meta-surj",
        #kind hComp = MathMap.RingHom
        andalso #domainName (#map hComp) = "Z"
        andalso #codomainName (#map hComp) = "Z/3Z"
        andalso #isSurjectiveOpt hComp = SOME true
        andalso #isInjectiveOpt hComp = NONE
        andalso #kernelGensOpt hComp = NONE
        andalso #imageGensOpt hComp = SOME [z 1]);
      Expect.that ("composeHom-preimage",
        case MathMap.preimageHom (hComp, z 2) of
          SOME x => MathMap.applyHom (hComp, x) = z 2
        | NONE => false);

      Expect.eq IntInf.toString ("composeHom-inj-apply", z 30, fn () => MathMap.applyHom (hInc6, z 5));
      Expect.that ("composeHom-inj-meta",
        #kind hInc6 = MathMap.GroupHom
        andalso #isInjectiveOpt hInc6 = SOME true
        andalso #kernelGensOpt hInc6 = SOME []
        andalso #imageGensOpt hInc6 = SOME [z 6]);
      Expect.that ("composeHom-inj-preimage",
        MathMap.preimageHom (hInc6, z 18) = SOME (z 3)
        andalso MathMap.preimageHom (hInc6, z 10) = NONE);

      (* hom_kind meet rules *)
      Expect.that ("homKind-meets",
        #kind (MathMap.composeHom (idField, idRing)) = MathMap.RingHom
        andalso #kind (MathMap.composeHom (idRing, idField)) = MathMap.RingHom
        andalso #kind (MathMap.composeHom (idAlg, idRing)) = MathMap.RingHom
        andalso #kind (MathMap.composeHom (idAlg, idMod)) = MathMap.ModuleHom
        andalso #kind (MathMap.composeHom (idGrp, idRing)) = MathMap.GeneralMap
        andalso #kind idSch = MathMap.SchemeMap
        andalso #kind idGen = MathMap.GeneralMap);

      (* makeIso, invertIso, composeIso, verifyIsoOn *)
      Expect.that ("makeIso-auto-preimage-and-flags",
        #isInjectiveOpt (#forward iso5) = SOME true
        andalso #isSurjectiveOpt (#forward iso5) = SOME true
        andalso MathMap.preimageHom (#forward iso5, z 7) = SOME (z 11));
      Expect.that ("composeIso-5-7",
        MathMap.verifyIsoOn (op =, op =) (iso57, z12Elems, z12Elems)
        andalso MathMap.applyHom (#forward iso57, z 1) = z 11);
      Expect.that ("crtIso-verify",
        MathMap.verifyIsoOn (op =, op =) (crtIso, z6Elems, z2x3Elems)
        andalso MathMap.verifyIsoOn (op =, op =) (crtInv, z2x3Elems, z6Elems));
      Expect.that ("crtIso-preimage",
        MathMap.preimageHom (#forward crtIso, (z 1, z 2)) = SOME (z 5)
        andalso MathMap.preimageHom (#forward crtInv, z 5) = SOME (z 1, z 2));
      let
        val badIso = MathMap.makeIso (hTimes5, hTimes7)
      in
        Expect.that ("verifyIsoOn-detects-mismatch",
          not (MathMap.verifyIsoOn (op =, op =) (badIso, z12Elems, z12Elems)))
      end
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
      Expect.eq IntInf.toString ("sqrtnInt-huge-n", z 1,
        fn () => MathBits.sqrtnInt (z 5, 1000000000));
      Expect.eq IntInf.toString ("sqrtnInt-2p100-m1", z 1,
        fn () => MathBits.sqrtnInt (IntInf.- (zpow2 100, z 1), 100));
      Expect.eq IntInf.toString ("sqrtnInt-2p100", z 2,
        fn () => MathBits.sqrtnInt (zpow2 100, 100));
      Expect.eq IntInf.toString ("sqrtnInt-2p100-p1", z 2,
        fn () => MathBits.sqrtnInt (IntInf.+ (zpow2 100, z 1), 100));
      expectMathError ("sqrtnInt-negx", MathError.Domain, fn () => MathBits.sqrtnInt (z ~1, 2));
      expectMathError ("sqrtnInt-n0", MathError.Domain, fn () => MathBits.sqrtnInt (z 10, 0));

      (* shift / bitTest / bitClear / bitSet / binary / valuation boundary regressions *)
      Expect.eq IntInf.toString ("shift-zero-huge", z 0, fn () => MathBits.shift (z 0, 1000000000));
      Expect.eq IntInf.toString ("shift-right-huge", z 0, fn () => MathBits.shift (z ~13, ~1000000000));
      (case Int.minInt of
         SOME minI =>
           Expect.eq IntInf.toString ("shift-right-minInt", z 0, fn () => MathBits.shift (z ~42, minI))
       | NONE => ());
      Expect.that ("bitTest-huge-pos", not (MathBits.bitTest (z 5, 1000000000)));
      Expect.that ("bitTest-huge-neg", MathBits.bitTest (z ~5, 1000000000));
      Expect.eq IntInf.toString ("bitClear-huge-pos", z 5, fn () => MathBits.bitClear (z 5, 1000000000));
      Expect.eq IntInf.toString ("bitSet-huge-neg", z ~5, fn () => MathBits.bitSet (z ~5, 1000000000));
      let
        val b30 = MathBits.binary (zpow2 30)
        val b60p5 = MathBits.binary (IntInf.+ (zpow2 60, z 5))
        val bigOdd3 = IntInf.pow (z 3, 200)
      in
        Expect.that ("binary-2p30",
          List.length b30 = 31 andalso hd b30 = 1 andalso List.all (fn bit => bit = 0) (tl b30));
        Expect.eq IntInf.toString ("binary-roundtrip-2p60+5",
          IntInf.+ (zpow2 60, z 5),
          fn () => MathBits.fromDigits (List.map z b60p5, z 2));
        Expect.that ("val-small-v-huge-x",
          MathBits.valuation (IntInf.* (z 2, bigOdd3), z 2) = SOME (1, bigOdd3));
        Expect.that ("val-2-in-4*big",
          MathBits.valuation (IntInf.* (z 4, bigOdd3), z 2) = SOME (2, bigOdd3));
        Expect.that ("val-31",
          MathBits.valuation (IntInf.* (zpow2 31, z 13), z 2) = SOME (31, z 13));
        Expect.that ("val-32",
          MathBits.valuation (IntInf.* (zpow2 32, z 13), z 2) = SOME (32, z 13))
      end;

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
      Expect.that ("isPower-neg64-NONE", MathBits.isPower (z ~64, NONE) = SOME (3, z ~4));
      Expect.that ("isPower-neg1024-NONE", MathBits.isPower (z ~1024, NONE) = SOME (5, z ~4));
      Expect.that ("isPower-neg16-NONE", MathBits.isPower (z ~16, NONE) = NONE);
      Expect.that ("isPower-3p40-NONE", MathBits.isPower (IntInf.pow (z 3, 40), NONE) = SOME (40, z 3));
      Expect.that ("isPower-mixed-2p6-101p3",
        MathBits.isPower (IntInf.* (z 64, IntInf.pow (z 101, 3)), NONE) = SOME (3, z 404));
      Expect.that ("isPower-101p11",
        MathBits.isPower (IntInf.pow (z 101, 11), NONE) = SOME (11, z 101));
      Expect.that ("isPower-neg-101p12",
        MathBits.isPower (IntInf.~ (IntInf.pow (z 101, 12)), NONE)
        = SOME (3, IntInf.~ (IntInf.pow (z 101, 4))));
      Expect.that ("isPower-101p11+1",
        MathBits.isPower (IntInf.+ (IntInf.pow (z 101, 11), z 1), NONE) = NONE);
      Expect.that ("isPower-101-prime",
        MathBits.isPower (z 101, NONE) = NONE);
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

  val tests =
    Test.describe "math/algebra/core"
      [Test.it "math-error" testMathError,
       Test.it "math-budget" testMathBudget,
       Test.it "math-alg-int-rat-gf2" testIntAndRatAndGf2,
       Test.it "math-alg-prime-field" testPrimeFieldFn,
       Test.it "ring-ctx" testRingCtx,
       Test.it "math-map" testMathMap,
       Test.it "math-bits" testMathBits]
end

structure AlgebraCoreTestMain =
  Main (struct val name = "math/algebra/core" val tests = AlgebraCoreTest.tests end)
val () = AlgebraCoreTestMain.main ()
