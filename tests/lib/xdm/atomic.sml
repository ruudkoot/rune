(* libraries: test/unit xml *)
(* Unit tests for XdmAtomic (docs/plans/lib/xml-part2.md, M4):
   all 46 XSD 1.1 built-in atomic types, subtype lattice, bounded integer
   ranges, float/double specials, hex/base64 binary validation, 7-property
   proleptic Gregorian date/time (year 0000, 24:00:00, DateTimeStamp,
   Appendix E duration arithmetic), full F&O section 19 cast matrix, and
   exact rational op:same-key / compareSameKey. *)
structure XdmAtomicTests =
struct
  val check = Expect.that
  open XdmAtomic

  fun parse (t, s) = parseLexical (t, s)
  fun canon a = canonicalString a

  fun expectCastCode (expected : string, f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle CastError {code, ...} => code = expected

  fun testTypesAndSubtypes () =
    let
      val allTypes = [
        AnyAtomicType, UntypedAtomic,
        String, NormalizedString, Token, Language, Nmtoken, Name, NCName, Id, IdRef, Entity,
        Boolean,
        Decimal, Integer,
        NonPositiveInteger, NegativeInteger, Long, Int, Short, Byte,
        NonNegativeInteger, UnsignedLong, UnsignedInt, UnsignedShort, UnsignedByte, PositiveInteger,
        Float, Double,
        Duration, YearMonthDuration, DayTimeDuration,
        DateTime, DateTimeStamp, Date, Time,
        GYearMonth, GYear, GMonthDay, GDay, GMonth,
        HexBinary, Base64Binary, AnyURI, QName, Notation
      ]
    in
      check ("46 builtin types", List.length allTypes = 46);
      check ("name roundtrip all 46",
        List.all (fn t => builtinFromName (builtinName t) = SOME t) allTypes);
      check ("all subtype of AnyAtomicType",
        List.all (fn t => isSubtypeOf (t, AnyAtomicType)) allTypes);
      check ("UnsignedByte <: Decimal", isSubtypeOf (UnsignedByte, Decimal));
      check ("Byte <: Integer", isSubtypeOf (Byte, Integer));
      check ("PositiveInteger <: NonNegativeInteger", isSubtypeOf (PositiveInteger, NonNegativeInteger));
      check ("DateTimeStamp <: DateTime", isSubtypeOf (DateTimeStamp, DateTime));
      check ("Id <: String", isSubtypeOf (Id, String));
      check ("YearMonthDuration <: Duration", isSubtypeOf (YearMonthDuration, Duration));
      check ("DayTimeDuration <: Duration", isSubtypeOf (DayTimeDuration, Duration));
      check ("Float not <: Double", not (isSubtypeOf (Float, Double)));
      check ("AnyURI not <: String", not (isSubtypeOf (AnyURI, String)));
      check ("Date not <: DateTime", not (isSubtypeOf (Date, DateTime)))
    end

  fun testStringsAndInts () =
    (check ("normalizedString replaces tabs/nl",
       canon (parse (NormalizedString, "a\tb\nc\rd")) = "a b c d");
     check ("token collapses ws",
       canon (parse (Token, "  a   b\tc  ")) = "a b c");
     check ("language valid", canon (parse (Language, "en-US")) = "en-US");
     check ("language invalid digit start", expectCastCode ("FORG0001", fn () => parse (Language, "123")));
     check ("language invalid too long", expectCastCode ("FORG0001", fn () => parse (Language, "abcdefghi")));
     check ("NMTOKEN valid", canon (parse (Nmtoken, "123-abc")) = "123-abc");
     check ("Name valid", canon (parse (Name, "p:local")) = "p:local");
     check ("NCName valid", canon (parse (NCName, "local_1")) = "local_1");
     check ("NCName rejects colon", expectCastCode ("FORG0001", fn () => parse (NCName, "p:local")));
     check ("ID valid", canon (parse (Id, "id1")) = "id1");
     check ("boolean true/1/false/0",
       canon (parse (Boolean, "1")) = "true" andalso
       canon (parse (Boolean, "0")) = "false" andalso
       canon (parse (Boolean, " true ")) = "true" andalso
       canon (parse (Boolean, "false")) = "false");
     check ("boolean rejects TRUE", expectCastCode ("FORG0001", fn () => parse (Boolean, "TRUE")));
     check ("byte bounds ok",
       canon (parse (Byte, "-128")) = "-128" andalso canon (parse (Byte, "127")) = "127");
     check ("byte overflow", expectCastCode ("FORG0001", fn () => parse (Byte, "128")));
     check ("byte underflow", expectCastCode ("FORG0001", fn () => parse (Byte, "-129")));
     check ("unsignedByte bounds",
       canon (parse (UnsignedByte, "0")) = "0" andalso canon (parse (UnsignedByte, "255")) = "255");
     check ("unsignedByte neg", expectCastCode ("FORG0001", fn () => parse (UnsignedByte, "-1")));
     check ("unsignedByte 256", expectCastCode ("FORG0001", fn () => parse (UnsignedByte, "256")));
     check ("positiveInteger 1 ok", canon (parse (PositiveInteger, "1")) = "1");
     check ("positiveInteger 0 bad", expectCastCode ("FORG0001", fn () => parse (PositiveInteger, "0")));
     check ("negativeInteger -1 ok", canon (parse (NegativeInteger, "-1")) = "-1");
     check ("negativeInteger 0 bad", expectCastCode ("FORG0001", fn () => parse (NegativeInteger, "0")));
     check ("long bounds",
       canon (parse (Long, "9223372036854775807")) = "9223372036854775807" andalso
       canon (parse (Long, "-9223372036854775808")) = "-9223372036854775808");
     check ("long overflow", expectCastCode ("FORG0001", fn () => parse (Long, "9223372036854775808")));
     check ("unsignedLong max",
       canon (parse (UnsignedLong, "18446744073709551615")) = "18446744073709551615");
     check ("unsignedLong overflow",
       expectCastCode ("FORG0001", fn () => parse (UnsignedLong, "18446744073709551616"))))

  fun testFloatsAndBinary () =
    (check ("double -0.0", canon (parse (Double, "-0.0")) = "-0");
     check ("double +0.0", canon (parse (Double, "0.0")) = "0");
     check ("double INF", canon (parse (Double, "INF")) = "INF");
     check ("double +INF (XSD 1.1)", canon (parse (Double, "+INF")) = "INF");
     check ("double -INF", canon (parse (Double, "-INF")) = "-INF");
     check ("double NaN", canon (parse (Double, "NaN")) = "NaN");
     check ("double fixed range", canon (parse (Double, "1234.5")) = "1234.5");
     check ("double 1e-6 fixed", canon (parse (Double, "1e-6")) = "0.000001");
     check ("double 1e6 sci", canon (parse (Double, "1e6")) = "1E6");
     check ("double 1.5e-7 sci", canon (parse (Double, "1.5e-7")) = "1.5E-7");
     check ("double rejects lowercase inf", expectCastCode ("FORG0001", fn () => parse (Double, "inf")));
     check ("float -0", canon (parse (Float, "-0")) = "-0");
     check ("float 0.1 shortest", canon (parse (Float, "0.1")) = "0.1");
     check ("float NaN", canon (parse (Float, "NaN")) = "NaN");
     check ("hexBinary canonical uppercase", canon (parse (HexBinary, "0aFf")) = "0AFF");
     check ("hexBinary odd fails", expectCastCode ("FORG0001", fn () => parse (HexBinary, "abc")));
     check ("base64Binary with ws", canon (parse (Base64Binary, " S G V s b G 8 = ")) = "SGVsbG8=");
     check ("base64Binary invalid pad bits rejected",
       expectCastCode ("FORG0001", fn () => parse (Base64Binary, "AB==")));
     check ("base64Binary valid 1-byte pad", canon (parse (Base64Binary, "AQ==")) = "AQ==");
     check ("hex <-> base64 roundtrip",
       canon (castBuiltin (castBuiltin (parse (HexBinary, "48656C6C6F"), Base64Binary), HexBinary)) = "48656C6C6F"))

  fun testDateTimeAndDuration () =
    let
      val dt1 = parse (DateTime, "2024-02-28T24:00:00Z")
      val dtY0 = parse (Date, "0000-02-29")
      val dtNeg = parse (DateTime, "-0001-12-31T24:00:00")
      val dJan31 = parse (Date, "2000-01-31")
      val dJan31NonLeap = parse (Date, "2001-01-31")
      val p1m = parse (YearMonthDuration, "P1M")
      val pt1s = parse (DayTimeDuration, "-PT1S")
      fun getDT a =
        case #value a of
          ADateTime d => d
        | ADate d => d
        | ATime d => d
        | _ => raise Domain
      fun getDur a =
        case #value a of
          ADuration d => d
        | _ => raise Domain
      val feb2000 = {builtin = Date, typeName = NONE, value = ADate (addDurationToDateTime (getDT dJan31, getDur p1m))}
      val feb2001 = {builtin = Date, typeName = NONE, value = ADate (addDurationToDateTime (getDT dJan31NonLeap, getDur p1m))}
      val prevYear = {builtin = Date, typeName = NONE, value = ADate (addDurationToDateTime (getDT (parse (Date, "2000-01-01")), getDur pt1s))}
      val timeWrap = {builtin = Time, typeName = NONE, value = ATime (addDurationToDateTime (getDT (parse (Time, "23:59:30")), getDur (parse (DayTimeDuration, "PT45S"))))}
      val subRes = subDateTimes (getDT (parse (DateTime, "2000-10-30T06:12:00-05:00")),
                                 getDT (parse (DateTime, "1999-11-28T09:00:00Z")),
                                 SOME 0)
      val subAtom = {builtin = DayTimeDuration, typeName = NONE, value = ADuration subRes}
    in
      check ("24:00:00 leap rollover", canon dt1 = "2024-02-29T00:00:00Z");
      check ("year 0000 is leap year (XSD 1.1)", canon dtY0 = "0000-02-29");
      check ("-0001-12-31T24:00:00 -> 0000-01-01", canon dtNeg = "0000-01-01T00:00:00");
      check ("time 24:00:00 -> 00:00:00", canon (parse (Time, "24:00:00Z")) = "00:00:00Z");
      check ("24:00:00.1 rejected", expectCastCode ("FORG0001", fn () => parse (Time, "24:00:00.1")));
      check ("non-leap 2023-02-29 rejected", expectCastCode ("FORG0001", fn () => parse (Date, "2023-02-29")));
      check ("century non-leap 1900-02-29 rejected", expectCastCode ("FORG0001", fn () => parse (Date, "1900-02-29")));
      check ("dateTimeStamp requires tz", expectCastCode ("FORG0001", fn () => parse (DateTimeStamp, "2026-01-01T00:00:00")));
      check ("dateTimeStamp +00:00 -> Z", canon (parse (DateTimeStamp, "2026-01-01T00:00:00+00:00")) = "2026-01-01T00:00:00Z");
      check ("tz 14:00 valid", canon (parse (DateTimeStamp, "2026-01-01T00:00:00+14:00")) = "2026-01-01T00:00:00+14:00");
      check ("tz 14:01 invalid", expectCastCode ("FORG0001", fn () => parse (DateTimeStamp, "2026-01-01T00:00:00+14:01")));
      check ("gYearMonth", canon (parse (GYearMonth, "2026-12Z")) = "2026-12Z");
      check ("gYear 5-digit", canon (parse (GYear, "10000")) = "10000");
      check ("gYear leading zero 5-digit bad", expectCastCode ("FORG0001", fn () => parse (GYear, "01000")));
      check ("gMonthDay --02-29 ok", canon (parse (GMonthDay, "--02-29")) = "--02-29");
      check ("gDay ---31", canon (parse (GDay, "---31")) = "---31");
      check ("gMonth --12", canon (parse (GMonth, "--12")) = "--12");
      check ("Appendix E pin leap", canon feb2000 = "2000-02-29");
      check ("Appendix E pin non-leap", canon feb2001 = "2001-02-28");
      check ("date - PT1S previous day", canon prevYear = "1999-12-31");
      check ("time wrap past midnight", canon timeWrap = "00:00:15");
      check ("subDateTimes with tz", canon subAtom = "P337DT2H12M");
      check ("duration canonical", canon (parse (Duration, "P1Y14MT65.50S")) = "P2Y2MT1M5.5S");
      check ("yearMonthDuration rejects D", expectCastCode ("FORG0001", fn () => parse (YearMonthDuration, "P1D")));
      check ("dayTimeDuration rejects Y", expectCastCode ("FORG0001", fn () => parse (DayTimeDuration, "P1Y")));
      check ("duration empty P bad", expectCastCode ("FORG0001", fn () => parse (Duration, "P")));
      check ("duration trailing T bad", expectCastCode ("FORG0001", fn () => parse (Duration, "P1DT")));
      check ("mulDuration by NaN -> FOCA0005",
        expectCastCode ("FOCA0005", fn () => mulDuration (getDur p1m, 0.0 / 0.0)));
      check ("mulDuration by INF -> FODT0002",
        expectCastCode ("FODT0002", fn () => mulDuration (getDur p1m, Real.posInf)));
      check ("divDuration by 0 -> FODT0002",
        expectCastCode ("FODT0002", fn () => divDuration (getDur p1m, 0.0)));
      check ("compareDates partial order indeterminate within 14h",
        compareDates (getDT (parse (DateTime, "2026-05-01T12:00:00Z")),
                      getDT (parse (DateTime, "2026-05-01T15:00:00")), NONE) = NONE);
      check ("compareDates partial order definite beyond 14h",
        compareDates (getDT (parse (DateTime, "2026-05-01T00:00:00Z")),
                      getDT (parse (DateTime, "2026-05-02T00:00:00")), NONE) = SOME LESS);
      check ("compareDates with implicitTz SOME 0",
        compareDates (getDT (parse (DateTime, "2026-05-01T12:00:00Z")),
                      getDT (parse (DateTime, "2026-05-01T12:00:00")), SOME 0) = SOME EQUAL)
    end

  fun testCastMatrix () =
    (check ("Date -> DateTime", canon (castBuiltin (parse (Date, "2026-12-07Z"), DateTime)) = "2026-12-07T00:00:00Z");
     check ("DateTime -> Time", canon (castBuiltin (parse (DateTime, "2026-12-07T14:15:16+02:00"), Time)) = "14:15:16+02:00");
     check ("DateTime -> GYearMonth", canon (castBuiltin (parse (DateTime, "2026-12-07T14:15:16Z"), GYearMonth)) = "2026-12Z");
     check ("DateTime untz -> DateTimeStamp FORG0001",
       expectCastCode ("FORG0001", fn () => castBuiltin (parse (DateTime, "2026-12-07T14:15:16"), DateTimeStamp)));
     check ("Double NaN -> Decimal FOCA0002",
       expectCastCode ("FOCA0002", fn () => castBuiltin (parse (Double, "NaN"), Decimal)));
     check ("Double INF -> Integer FOCA0002",
       expectCastCode ("FOCA0002", fn () => castBuiltin (parse (Double, "INF"), Integer)));
     check ("Integer 300 -> Byte FOCA0003",
       expectCastCode ("FOCA0003", fn () => castBuiltin (parse (Integer, "300"), Byte)));
     check ("Decimal 2.9 -> Integer truncates",
       canon (castBuiltin (parse (Decimal, "-2.9"), Integer)) = "-2");
     check ("Double -0.0 -> Boolean false",
       canon (castBuiltin (parse (Double, "-0.0"), Boolean)) = "false");
     check ("Double NaN -> Boolean false",
       canon (castBuiltin (parse (Double, "NaN"), Boolean)) = "false");
     check ("Boolean true -> Integer 1",
       canon (castBuiltin (parse (Boolean, "true"), Integer)) = "1");
     check ("Duration -> YearMonthDuration drops seconds",
       canon (castBuiltin (parse (Duration, "P1Y2M3DT4H"), YearMonthDuration)) = "P1Y2M");
     check ("Duration -> DayTimeDuration drops months",
       canon (castBuiltin (parse (Duration, "P1Y2M3DT4H"), DayTimeDuration)) = "P3DT4H");
     check ("Boolean -> Date XPTY0004",
       expectCastCode ("XPTY0004", fn () => castBuiltin (parse (Boolean, "true"), Date)));
     check ("cast to AnyAtomicType XPST0080",
       expectCastCode ("XPST0080", fn () => castBuiltin (parse (String, "a"), AnyAtomicType)));
     check ("cast to Notation XPST0080",
       expectCastCode ("XPST0080", fn () => castBuiltin (parse (String, "a"), Notation))))

  fun testSameKeyAndExactComparison () =
    let
      val bigInt = parse (Integer, "9007199254740993")
      val bigDbl = parse (Double, "9007199254740992.0e0")
      val exactInt = parse (Integer, "9007199254740992")
      val dec01 = parse (Decimal, "0.1")
      val dbl01 = parse (Double, "0.1")
      val dec05 = parse (Decimal, "0.5")
      val dbl05 = parse (Double, "0.5")
      val flt05 = parse (Float, "0.5")
      val nanF = parse (Float, "NaN")
      val nanD = parse (Double, "NaN")
      val negZ = parse (Double, "-0.0")
      val posZ = parse (Float, "0.0")
      val intZ = parse (Integer, "0")
      val decZ = parse (Decimal, "0.0")
      val pInfF = parse (Float, "INF")
      val pInfD = parse (Double, "INF")
      val nInfD = parse (Double, "-INF")
      val s1 = parse (String, "abc")
      val u1 = parse (UntypedAtomic, "abc")
      val uri1 = parse (AnyURI, "abc")
      val dtZ = parse (DateTime, "2026-01-01T00:00:00Z")
      val dtPlus2 = parse (DateTime, "2026-01-01T02:00:00+02:00")
      val dtNoTz = parse (DateTime, "2026-01-01T00:00:00")
      val durY = parse (Duration, "P1Y")
      val durM = parse (YearMonthDuration, "P12M")
      val hx = parse (HexBinary, "41")
      val b64 = parse (Base64Binary, "QQ==")
      val q1 = mkAtomic (QName, AQName {uri = SOME "urn:a", localName = "x", prefix = SOME "p1"})
      val q2 = mkAtomic (QName, AQName {uri = SOME "urn:a", localName = "x", prefix = SOME "p2"})
      val sampleKeys = [s1, parse (String, "abd"), nanD, nInfD, intZ, dec01, dbl01, dec05, bigDbl, bigInt, pInfD,
                        parse (Boolean, "false"), parse (Boolean, "true"), dtNoTz, dtZ, durY, hx, b64, q1]
      fun checkTotalOrder xs =
        List.all (fn a =>
          List.all (fn b =>
            let
              val ab = compareSameKey (a, b)
              val ba = compareSameKey (b, a)
              val antiSym =
                (ab = EQUAL andalso ba = EQUAL) orelse
                (ab = LESS andalso ba = GREATER) orelse
                (ab = GREATER andalso ba = LESS)
              val eqConsistent = (sameKey (a, b) = (ab = EQUAL))
            in
              antiSym andalso eqConsistent
            end) xs) xs
    in
      check ("2^53+1 != 2^53 double", not (sameKey (bigInt, bigDbl)));
      check ("2^53+1 > 2^53 double", compareNumericExact (bigInt, bigDbl) = SOME GREATER);
      check ("2^53 == 2^53 double", sameKey (exactInt, bigDbl));
      check ("decimal 0.1 != double 0.1", not (sameKey (dec01, dbl01)));
      check ("double 0.1 > decimal 0.1", compareNumericExact (dbl01, dec01) = SOME GREATER);
      check ("0.5 equal across dec/dbl/flt", sameKey (dec05, dbl05) andalso sameKey (dec05, flt05));
      check ("NaN == NaN in sameKey", sameKey (nanF, nanD));
      check ("compareNumericExact NaN is NONE", compareNumericExact (nanD, intZ) = NONE);
      check ("zeros equal across all numeric types",
        sameKey (negZ, posZ) andalso sameKey (negZ, intZ) andalso sameKey (negZ, decZ));
      check ("+INF equal float/double", sameKey (pInfF, pInfD));
      check ("-INF < 0 < +INF",
        compareSameKey (nInfD, intZ) = LESS andalso compareSameKey (intZ, pInfD) = LESS);
      check ("string/untyped/anyURI unify", sameKey (s1, u1) andalso sameKey (s1, uri1));
      check ("tz vs no-tz never equal", not (sameKey (dtZ, dtNoTz)));
      check ("same UTC instant equal", sameKey (dtZ, dtPlus2));
      check ("P1Y == P12M across duration subtypes", sameKey (durY, durM));
      check ("hexBinary != base64Binary", not (sameKey (hx, b64)));
      check ("QName ignores prefix", sameKey (q1, q2));
      check ("compareSameKey strict total order", checkTotalOrder sampleKeys)
    end

  fun testAuditRegressions () =
    let
      val zeros49999 = String.implode (List.tabulate (49999, fn _ => #"0"))
      val tinyDec = parse (Decimal, "0." ^ zeros49999 ^ "1")
      val justAboveOne = parse (Decimal, "1." ^ zeros49999 ^ "1")
      val dblOne = parse (Double, "1.0")
      val dblMinPos = mkAtomic (Double, ADouble Real.minPos)
      val exactMinPosDec =
        let
          val p = IntInf.toString (IntInf.pow (IntInf.fromInt 5, 1074))
          val pad = String.implode (List.tabulate (1074 - size p, fn _ => #"0"))
        in
          parse (Decimal, "0." ^ pad ^ p)
        end
      val minPosPlus =
        let
          val p = IntInf.toString (IntInf.+ (IntInf.pow (IntInf.fromInt 5, 1074), IntInf.fromInt 1))
          val pad = String.implode (List.tabulate (1074 - size p, fn _ => #"0"))
        in
          parse (Decimal, "0." ^ pad ^ p)
        end
      fun getDur a = case #value a of ADuration d => d | _ => raise Domain
      fun canonDur d = canon {builtin = YearMonthDuration, typeName = NONE, value = ADuration d}
    in
      (* XSD trailing-dot float/double literals (SML Real.scan bug fix) *)
      check ("double 1.e2 = 100", canon (parse (Double, "1.e2")) = "100");
      check ("double 1.E-5 = 0.00001", canon (parse (Double, "1.E-5")) = "0.00001");
      check ("double 5. = 5", canon (parse (Double, "5.")) = "5");
      check ("double -2.e3 = -2000", canon (parse (Double, "-2.e3")) = "-2000");
      check ("float 1.e2 = 100", canon (parse (Float, "1.e2")) = "100");
      check ("float 5. = 5", canon (parse (Float, "5.")) = "5");
      check ("double -1e-500 underflows to -0", canon (parse (Double, "-1e-500")) = "-0");
      check ("double 1e500 overflows to INF", canon (parse (Double, "1e500")) = "INF");
      check ("double -1e500 overflows to -INF", canon (parse (Double, "-1e500")) = "-INF");

      (* Exact subnormal & huge-scale comparison without IntInf DoS *)
      check ("Real.minPos == 5^1074 * 10^-1074", sameKey (dblMinPos, exactMinPosDec));
      check ("Real.minPos < (5^1074 + 1) * 10^-1074", compareNumericExact (dblMinPos, minPosPlus) = SOME LESS);
      check ("Real.minPos > 10^-50000 (fast)", compareNumericExact (dblMinPos, tinyDec) = SOME GREATER);
      check ("1.0 < 1 + 10^-50000 (fast)", compareNumericExact (dblOne, justAboveOne) = SOME LESS);

      (* Negative years & proleptic Gregorian leap years *)
      check ("-0000-01-01 normalizes to 0000-01-01", canon (parse (Date, "-0000-01-01")) = "0000-01-01");
      check ("-0004-02-29 is leap year", canon (parse (Date, "-0004-02-29")) = "-0004-02-29");
      check ("-0100-02-29 is not leap year", expectCastCode ("FORG0001", fn () => parse (Date, "-0100-02-29")));
      check ("-0400-02-29 is leap year", canon (parse (Date, "-0400-02-29")) = "-0400-02-29");

      (* Overflow / DoS error codes on extreme date/time/duration/int literals *)
      check ("huge fractional seconds raises FODT0001",
        expectCastCode ("FODT0001", fn () =>
          parse (DateTime, "2026-01-01T00:00:00." ^ String.implode (List.tabulate (110000, fn _ => #"1")))));
      check ("huge year raises FODT0001",
        expectCastCode ("FODT0001", fn () =>
          parse (Date, "1" ^ String.implode (List.tabulate (25, fn _ => #"0")) ^ "-01-01")));
      check ("huge duration years raises FODT0002",
        expectCastCode ("FODT0002", fn () =>
          parse (Duration, "P" ^ String.implode (List.tabulate (40, fn _ => #"9")) ^ "Y")));
      check ("huge duration frac seconds raises FODT0002",
        expectCastCode ("FODT0002", fn () =>
          parse (DayTimeDuration, "PT0." ^ String.implode (List.tabulate (110000, fn _ => #"1")) ^ "S")));
      check ("bounded byte rejects 50k-digit integer quickly with FORG0001",
        expectCastCode ("FORG0001", fn () => parse (Byte, "1" ^ zeros49999)));

      (* Exact single-step divDuration rounding on months *)
      check ("P1M / 2.0 -> P1M", canonDur (divDuration (getDur (parse (YearMonthDuration, "P1M")), 2.0)) = "P1M");
      check ("-P1M / 2.0 -> P0M", canonDur (divDuration (getDur (parse (YearMonthDuration, "-P1M")), 2.0)) = "P0M");
      check ("-P3M / 2.0 -> -P1M", canonDur (divDuration (getDur (parse (YearMonthDuration, "-P3M")), 2.0)) = "-P1M");
      check ("P3M / 2.0 -> P2M", canonDur (divDuration (getDur (parse (YearMonthDuration, "P3M")), 2.0)) = "P2M");

      (* Cast matrix: untypedAtomic -> QName is XPTY0004 per F&O 3.1 section 19.1 *)
      check ("untypedAtomic -> QName raises XPTY0004",
        expectCastCode ("XPTY0004", fn () => castBuiltin (parse (UntypedAtomic, "foo"), QName)));

      (* mkAtomic payload validation *)
      check ("mkAtomic rejects invalid NCName",
        expectCastCode ("FORG0001", fn () => mkAtomic (NCName, AString "a:b")));
      check ("mkAtomic rejects mixed-sign duration",
        expectCastCode ("FORG0001", fn () =>
          mkAtomic (Duration, ADuration {months = IntInf.fromInt 1, seconds = XdmDecimal.fromInt ~5})));
      check ("mkAtomic rejects out-of-range tz",
        expectCastCode ("XPTY0004", fn () =>
          mkAtomic (Date, ADate {year = SOME (IntInf.fromInt 2026), month = SOME 1, day = SOME 1,
                                 hour = NONE, minute = NONE, second = NONE, tzMinutes = SOME 900})));
      check ("mkAtomic rejects incomplete DateTime",
        expectCastCode ("XPTY0004", fn () =>
          mkAtomic (DateTime, ADateTime {year = NONE, month = SOME 1, day = SOME 1,
                                         hour = SOME 0, minute = SOME 0, second = SOME XdmDecimal.zero,
                                         tzMinutes = NONE})));

      (* Remaining integer subtype bounds *)
      check ("int32 bounds",
        canon (parse (Int, "-2147483648")) = "-2147483648" andalso
        canon (parse (Int, "2147483647")) = "2147483647" andalso
        expectCastCode ("FORG0001", fn () => parse (Int, "2147483648")));
      check ("short & unsignedShort bounds",
        canon (parse (Short, "-32768")) = "-32768" andalso
        canon (parse (UnsignedShort, "65535")) = "65535" andalso
        expectCastCode ("FORG0001", fn () => parse (UnsignedShort, "65536")));
      check ("unsignedInt bounds",
        canon (parse (UnsignedInt, "4294967295")) = "4294967295" andalso
        expectCastCode ("FORG0001", fn () => parse (UnsignedInt, "4294967296")));
      check ("nonPositiveInteger & nonNegativeInteger",
        canon (parse (NonPositiveInteger, "0")) = "0" andalso
        expectCastCode ("FORG0001", fn () => parse (NonPositiveInteger, "1")) andalso
        canon (parse (NonNegativeInteger, "0")) = "0" andalso
        expectCastCode ("FORG0001", fn () => parse (NonNegativeInteger, "-1")))
    end

  val tests =
    Test.describe "xdm/atomic"
      [Test.it "types-and-subtypes" testTypesAndSubtypes,
       Test.it "strings-and-ints" testStringsAndInts,
       Test.it "floats-and-binary" testFloatsAndBinary,
       Test.it "datetime-and-duration" testDateTimeAndDuration,
       Test.it "cast-matrix" testCastMatrix,
       Test.it "same-key-and-exact-numeric" testSameKeyAndExactComparison,
       Test.it "audit-regressions" testAuditRegressions]
end

structure XdmAtomicTestsMain = Main (struct val name = "xdm/atomic" val tests = XdmAtomicTests.tests end)
val () = XdmAtomicTestsMain.main ()
