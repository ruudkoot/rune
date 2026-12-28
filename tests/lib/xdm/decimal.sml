(* libraries: test/unit *)
(* Unit tests for XdmDecimal (docs/plans/lib/xml-part2.md, M4):
   exact normalized decimal arithmetic, XPath canonical lexical formatting,
   precision division, idiv/rem, XPath half-toward-+inf rounding, banker's
   roundHalfToEven, floor/ceiling/truncation, and IEEE 754 conversions. *)
structure XdmDecimalTests =
struct
  val check = Expect.that

  fun dec s = valOf (XdmDecimal.fromString s)
  fun str d = XdmDecimal.toString d

  fun testParseAndFormat () =
    (check ("zero", str XdmDecimal.zero = "0");
     check ("one", str XdmDecimal.one = "1");
     check ("fromInt neg", str (XdmDecimal.fromInt ~123) = "-123");
     check ("fromIntInf huge",
       str (XdmDecimal.fromIntInf (valOf (IntInf.fromString "123456789012345678901234567890"))) =
       "123456789012345678901234567890");
     check ("strip trailing frac zeros", str (dec "12.00") = "12");
     check ("strip half trailing", str (dec "0.50") = "0.5");
     check ("neg zero normalizes", str (dec "-0.0") = "0");
     check ("plus zero normalizes", str (dec "+000.000") = "0");
     check ("leading dot", str (dec ".5") = "0.5");
     check ("trailing dot", str (dec "5.") = "5");
     check ("neg small", str (dec "-0.0050") = "-0.005");
     check ("whitespace trim", str (dec " \t\n +0012.3400 \r ") = "12.34");
     check ("reject empty", not (isSome (XdmDecimal.fromString "")));
     check ("reject bare dot", not (isSome (XdmDecimal.fromString ".")));
     check ("reject plus dot", not (isSome (XdmDecimal.fromString "+.")));
     check ("reject sci lower", not (isSome (XdmDecimal.fromString "1e5")));
     check ("reject sci upper", not (isSome (XdmDecimal.fromString "1.5E2")));
     check ("reject sml tilde", not (isSome (XdmDecimal.fromString "~1.5")));
     check ("reject NaN", not (isSome (XdmDecimal.fromString "NaN")));
     check ("reject INF", not (isSome (XdmDecimal.fromString "INF")));
     check ("reject double dot", not (isSome (XdmDecimal.fromString "1.2.3")));
     check ("reject inner space", not (isSome (XdmDecimal.fromString "1 2"))))

  fun testArithmetic () =
    (check ("0.1 + 0.2 = 0.3", str (XdmDecimal.add (dec "0.1", dec "0.2")) = "0.3");
     check ("cancel to zero", str (XdmDecimal.sub (dec "1.25", dec "1.250")) = "0");
     check ("1.0 - 0.3 = 0.7", str (XdmDecimal.sub (dec "1.0", dec "0.3")) = "0.7");
     check ("mul exact", str (XdmDecimal.mul (dec "1.25", dec "0.4")) = "0.5");
     check ("mul neg", str (XdmDecimal.mul (dec "-2.5", dec "0.04")) = "-0.1");
     check ("mul zero", str (XdmDecimal.mul (dec "123.456", XdmDecimal.zero)) = "0");
     check ("div 1/3 @ 6", str (XdmDecimal.divWithPrecision 6 (XdmDecimal.one, XdmDecimal.fromInt 3)) = "0.333333");
     check ("div 2/3 @ 6", str (XdmDecimal.divWithPrecision 6 (XdmDecimal.fromInt 2, XdmDecimal.fromInt 3)) = "0.666667");
     check ("div 1/2 @ 18 strips zeros", str (XdmDecimal.divWithPrecision 18 (XdmDecimal.one, XdmDecimal.fromInt 2)) = "0.5");
     check ("div neg/pos", str (XdmDecimal.divWithPrecision 4 (dec "-1", dec "3")) = "-0.3333");
     check ("div neg/neg", str (XdmDecimal.divWithPrecision 4 (dec "-2", dec "-3")) = "0.6667");
     check ("div banker tie even", str (XdmDecimal.divWithPrecision 2 (dec "1.005", dec "1")) = "1");
     check ("div banker tie odd", str (XdmDecimal.divWithPrecision 2 (dec "1.015", dec "1")) = "1.02");
     check ("div by zero raises",
       (ignore (XdmDecimal.divWithPrecision 6 (XdmDecimal.one, XdmDecimal.zero)); false)
       handle XdmDecimal.DivideByZero => true);
     check ("div huge prec overflow",
       (ignore (XdmDecimal.divWithPrecision 1000000 (XdmDecimal.one, XdmDecimal.fromInt 3)); false)
       handle XdmDecimal.DecimalOverflow => true);
     check ("idiv pos", XdmDecimal.idiv (dec "10.5", dec "3") = IntInf.fromInt 3);
     check ("idiv neg", XdmDecimal.idiv (dec "-10.5", dec "3") = IntInf.fromInt ~3);
     check ("idiv neg divisor", XdmDecimal.idiv (dec "3.5", dec "-2") = IntInf.fromInt ~1);
     check ("idiv by zero raises",
       (ignore (XdmDecimal.idiv (XdmDecimal.one, XdmDecimal.zero)); false)
       handle XdmDecimal.DivideByZero => true);
     check ("rem frac", str (XdmDecimal.rem (dec "4.5", dec "1.2")) = "0.9");
     check ("rem neg", str (XdmDecimal.rem (dec "-4.5", dec "1.2")) = "-0.9");
     check ("rem exact", str (XdmDecimal.rem (dec "6", dec "-2")) = "0");
     check ("rem by zero raises",
       (ignore (XdmDecimal.rem (XdmDecimal.one, XdmDecimal.zero)); false)
       handle XdmDecimal.DivideByZero => true);
     check ("neg", str (XdmDecimal.neg (dec "3.5")) = "-3.5");
     check ("neg zero", str (XdmDecimal.neg XdmDecimal.zero) = "0");
     check ("abs neg", str (XdmDecimal.abs (dec "-3.5")) = "3.5");
     check ("compare equal scales", XdmDecimal.compare (dec "1.500", dec "1.5") = EQUAL);
     check ("compare less", XdmDecimal.compare (dec "-2.1", dec "-2.0") = LESS);
     check ("compare greater", XdmDecimal.compare (dec "0.001", dec "0.0009") = GREATER))

  fun testRounding () =
    (check ("round 2.5 -> 3", str (XdmDecimal.round (dec "2.5", 0)) = "3");
     check ("round -2.5 -> -2", str (XdmDecimal.round (dec "-2.5", 0)) = "-2");
     check ("round -2.51 -> -3", str (XdmDecimal.round (dec "-2.51", 0)) = "-3");
     check ("round -0.5 -> 0", str (XdmDecimal.round (dec "-0.5", 0)) = "0");
     check ("round 0.5 -> 1", str (XdmDecimal.round (dec "0.5", 0)) = "1");
     check ("round prec 1 pos", str (XdmDecimal.round (dec "2.55", 1)) = "2.6");
     check ("round prec 1 neg", str (XdmDecimal.round (dec "-2.55", 1)) = "-2.5");
     check ("round neg prec pos", str (XdmDecimal.round (dec "35650", ~2)) = "35700");
     check ("round neg prec neg", str (XdmDecimal.round (dec "-35650", ~2)) = "-35600");
     check ("round huge neg prec", str (XdmDecimal.round (dec "12345", ~1000000)) = "0");
     check ("roundHalfToEven 2.5 -> 2", str (XdmDecimal.roundHalfToEven (dec "2.5", 0)) = "2");
     check ("roundHalfToEven 3.5 -> 4", str (XdmDecimal.roundHalfToEven (dec "3.5", 0)) = "4");
     check ("roundHalfToEven -2.5 -> -2", str (XdmDecimal.roundHalfToEven (dec "-2.5", 0)) = "-2");
     check ("roundHalfToEven -3.5 -> -4", str (XdmDecimal.roundHalfToEven (dec "-3.5", 0)) = "-4");
     check ("roundHalfToEven prec 2 even", str (XdmDecimal.roundHalfToEven (dec "0.125", 2)) = "0.12");
     check ("roundHalfToEven prec 2 odd", str (XdmDecimal.roundHalfToEven (dec "0.135", 2)) = "0.14");
     check ("roundHalfToEven neg prec even", str (XdmDecimal.roundHalfToEven (dec "4650", ~2)) = "4600");
     check ("roundHalfToEven neg prec odd", str (XdmDecimal.roundHalfToEven (dec "4750", ~2)) = "4800");
     check ("floor pos", XdmDecimal.floor (dec "2.9") = IntInf.fromInt 2);
     check ("floor neg", XdmDecimal.floor (dec "-2.1") = IntInf.fromInt ~3);
     check ("floor exact neg", XdmDecimal.floor (dec "-2.0") = IntInf.fromInt ~2);
     check ("ceiling pos", XdmDecimal.ceiling (dec "2.1") = IntInf.fromInt 3);
     check ("ceiling neg", XdmDecimal.ceiling (dec "-2.9") = IntInf.fromInt ~2);
     check ("ceiling exact", XdmDecimal.ceiling (dec "2.0") = IntInf.fromInt 2);
     check ("trunc pos", XdmDecimal.toIntInfTrunc (dec "2.9") = IntInf.fromInt 2);
     check ("trunc neg", XdmDecimal.toIntInfTrunc (dec "-2.9") = IntInf.fromInt ~2))

  fun testRealConversions () =
    (check ("fromReal 0.1", Option.map str (XdmDecimal.fromReal 0.1) = SOME "0.1");
     check ("fromReal -2.5", Option.map str (XdmDecimal.fromReal ~2.5) = SOME "-2.5");
     check ("fromReal -0.0", Option.map str (XdmDecimal.fromReal (Real.~ 0.0)) = SOME "0");
     check ("fromReal NaN NONE", not (isSome (XdmDecimal.fromReal (0.0 / 0.0))));
     check ("fromReal posInf NONE", not (isSome (XdmDecimal.fromReal Real.posInf)));
     check ("fromReal negInf NONE", not (isSome (XdmDecimal.fromReal Real.negInf)));
     check ("toReal exact half", Real.== (XdmDecimal.toReal (dec "0.5"), 0.5));
     check ("toReal neg", Real.== (XdmDecimal.toReal (dec "-12.25"), ~12.25));
     check ("toReal32 exact half", Real32.== (XdmDecimal.toReal32 (dec "0.5"), Real32.fromLarge IEEEReal.TO_NEAREST 0.5));
     check ("toReal32 overflow inf", not (Real32.isFinite (XdmDecimal.toReal32 (XdmDecimal.fromIntInf (IntInf.pow (IntInf.fromInt 10, 50)))))))

  fun testEdgeCasesAndSecurity () =
    let
      val zeros120k = String.implode (List.tabulate (120000, fn _ => #"0"))
      val ones2000 = "1." ^ String.implode (List.tabulate (2000, fn _ => #"5"))
      val bigDec = dec ones2000
      val r64 = XdmDecimal.toReal bigDec
      val r32 = XdmDecimal.toReal32 bigDec
    in
      check ("fromString 120k trailing zeros -> 0",
        Option.map str (XdmDecimal.fromString ("0." ^ zeros120k)) = SOME "0");
      check ("fromString 120k leading zeros -> 42",
        Option.map str (XdmDecimal.fromString (zeros120k ^ "42")) = SOME "42");
      check ("fromString 120k significant digits raises DecimalOverflow",
        (ignore (XdmDecimal.fromString ("1" ^ zeros120k)); false)
        handle XdmDecimal.DecimalOverflow => true);
      check ("round with Int.minInt does not raise Overflow",
        case Int.minInt of
          SOME mn => str (XdmDecimal.round (dec "123.45", mn)) = "0"
        | NONE => true);
      check ("roundHalfToEven with Int.minInt does not raise Overflow",
        case Int.minInt of
          SOME mn => str (XdmDecimal.roundHalfToEven (dec "123.45", mn)) = "0"
        | NONE => true);
      check ("round with Int.maxInt leaves value unchanged",
        case Int.maxInt of
          SOME mx => str (XdmDecimal.round (dec "123.45", mx)) = "123.45"
        | NONE => true);
      check ("divWithPrecision huge negative scale underflows to 0 cleanly",
        str (XdmDecimal.divWithPrecision ~60000
               (dec ("0." ^ String.implode (List.tabulate (60000, fn _ => #"0")) ^ "1"),
                XdmDecimal.one)) = "0");
      check ("2000-digit decimal toReal / toReal32 rounds cleanly",
        Real.isFinite r64 andalso Real.> (r64, 1.55) andalso Real.< (r64, 1.56) andalso
        Real32.isFinite r32)
    end

  val tests =
    Test.describe "xdm/decimal"
      [Test.it "parse-and-format" testParseAndFormat,
       Test.it "arithmetic" testArithmetic,
       Test.it "rounding" testRounding,
       Test.it "real-conversions" testRealConversions,
       Test.it "edge-cases-and-security" testEdgeCasesAndSecurity]
end

structure XdmDecimalTestsMain = Main (struct val name = "xdm/decimal" val tests = XdmDecimalTests.tests end)
val () = XdmDecimalTestsMain.main ()
