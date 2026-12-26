(* libraries: test/unit calendar *)
(* Unit tests for FormulaNumFmt: ECMA-376 built-ins, 4-section & conditional formats,
   exact high-precision decimals, text formatting, and Date1900/Date1904/Lotus leap bug. *)
structure FormulaNumFmtTests =
struct
  val check = Expect.that

  fun testBuiltinsAndDateCheck () =
    (
      check ("builtin 0 / 14 / 22 / 49",
             FormulaNumFmt.builtinCode 0 = SOME "General"
             andalso FormulaNumFmt.builtinCode 14 = SOME "mm-dd-yy"
             andalso FormulaNumFmt.builtinCode 22 = SOME "m/d/yy h:mm"
             andalso FormulaNumFmt.builtinCode 49 = SOME "@"
             andalso not (isSome (FormulaNumFmt.builtinCode 99)));
      check ("isDateFormat detects dates and ignores quoted literals / colors",
             FormulaNumFmt.isDateFormat "yyyy-mm-dd"
             andalso FormulaNumFmt.isDateFormat "[Red]h:mm:ss"
             andalso not (FormulaNumFmt.isDateFormat "#,##0.00")
             andalso not (FormulaNumFmt.isDateFormat "\"yyyy\"#,##0"))
    )

  fun testRealAndDecimalFormatting () =
    let
      val fmtComma = FormulaNumFmt.compile "#,##0.00"
      val fmtSections = FormulaNumFmt.compile "#,##0.00;(#,##0.00);\"-\";\"Text:\"@ "
      val fmtCond = FormulaNumFmt.compile "[>=1000]\"BIG\";[<0]\"NEG\";\"MID\""
      val fmtPct = FormulaNumFmt.compile "0.0%"
      val exactDec = {
        sign = 1,
        mantissa = Option.valOf (IntInf.fromString "12345678901234567890"),
        scale = 4
      }
      val sReal = FormulaNumFmt.formatReal {dateSystem = FormulaNumFmt.Date1900} fmtComma 1234.5
      val sNeg = FormulaNumFmt.formatReal {dateSystem = FormulaNumFmt.Date1900} fmtSections ~42.5
      val sZero = FormulaNumFmt.formatReal {dateSystem = FormulaNumFmt.Date1900} fmtSections 0.0
      val sCondBig = FormulaNumFmt.formatReal {dateSystem = FormulaNumFmt.Date1900} fmtCond 1500.0
      val sCondNeg = FormulaNumFmt.formatReal {dateSystem = FormulaNumFmt.Date1900} fmtCond ~1.0
      val sCondMid = FormulaNumFmt.formatReal {dateSystem = FormulaNumFmt.Date1900} fmtCond 50.0
      val sPct = FormulaNumFmt.formatReal {dateSystem = FormulaNumFmt.Date1900} fmtPct 0.125
      val sExact = FormulaNumFmt.formatDecimal {dateSystem = FormulaNumFmt.Date1900} (FormulaNumFmt.compile "#,##0.0000") exactDec
      val sText = FormulaNumFmt.formatText fmtSections "Hi"
    in
      check ("comma formatReal", sReal = "1,234.50");
      check ("4-section negative & zero", sNeg = "(42.50)" andalso sZero = "-");
      check ("conditional sections", sCondBig = "BIG" andalso sCondNeg = "NEG" andalso sCondMid = "MID");
      check ("percent formatReal", sPct = "12.5%");
      check ("exact decimal >53-bit precision preserved",
             sExact = "1,234,567,890,123,456.7890");
      check ("4-section text formatText", sText = "Text:Hi ")
    end

  fun testSerialDatesAndLotusBug () =
    let
      val dt61 = FormulaNumFmt.serialToDateTime FormulaNumFmt.Date1900 61.5
      val dt1904 = FormulaNumFmt.serialToDateTime FormulaNumFmt.Date1904 1.0
      val p = DateTime.makePlain (
        CivilDate.fromYmd {year = 2025, month = 3, day = 15},
        TimeOfDay.fromHms {hour = 14, minute = 30, second = 0}
      )
      val ser = FormulaNumFmt.dateTimeToSerial FormulaNumFmt.Date1900 p
      val fmtDt = FormulaNumFmt.compile "yyyy-mm-dd hh:mm"
      val formatted = FormulaNumFmt.formatReal {dateSystem = FormulaNumFmt.Date1900} fmtDt ser
      val formatted60 = FormulaNumFmt.formatReal {dateSystem = FormulaNumFmt.Date1900} fmtDt 60.5
    in
      check ("isLotusLeapBugSerial",
             FormulaNumFmt.isLotusLeapBugSerial FormulaNumFmt.Date1900 60.0
             andalso FormulaNumFmt.isLotusLeapBugSerial FormulaNumFmt.Date1900 60.9
             andalso not (FormulaNumFmt.isLotusLeapBugSerial FormulaNumFmt.Date1900 61.0)
             andalso not (FormulaNumFmt.isLotusLeapBugSerial FormulaNumFmt.Date1904 60.0));
      check ("serial 60.5 -> NONE from serialToDateTime, 1900-02-29 12:00 formatted",
             not (isSome (FormulaNumFmt.serialToDateTime FormulaNumFmt.Date1900 60.5))
             andalso formatted60 = "1900-02-29 12:00");
      check ("serial 61.5 -> 1900-03-01 12:00",
             case dt61 of
               SOME pl =>
                 let
                   val d = CivilDate.toYmd (DateTime.plainDate pl)
                   val t = TimeOfDay.toHmsNano (DateTime.plainTime pl)
                 in #year d = 1900 andalso #month d = 3 andalso #day d = 1
                    andalso #hour t = 12
                 end
             | NONE => false);
      check ("Date1904 serial 1 -> 1904-01-02",
             case dt1904 of
               SOME pl =>
                 let val d = CivilDate.toYmd (DateTime.plainDate pl)
                 in #year d = 1904 andalso #month d = 1 andalso #day d = 2
                 end
             | NONE => false);
      check ("dateTimeToSerial + formatReal date time",
             formatted = "2025-03-15 14:30")
    end

  (* the number of a condition: both parts, and many digits *)
  fun testConditionNumbers () =
    let
      fun shows (code, x) =
        FormulaNumFmt.formatReal {dateSystem = FormulaNumFmt.Date1900} (FormulaNumFmt.compile (code ^ "\"yes\";\"no\"")) x
      val zeros = CharVector.tabulate (50000, fn _ => #"0")
    in
      List.app (fn (code, x, want) => check (String.substring (code, 0, Int.min (size code, 20)), shows (code, x) = want))
        [("[>=1234.5]", 1234.5, "yes"), ("[>=1234.5]", 1234.25, "no"), ("[>=0.0625]", 0.0625, "yes"), ("[<.5]", 0.25, "yes"),
         ("[=12.50e1]", 125.0, "yes"), ("[>=1" ^ zeros ^ "]", 1E300, "no"), ("[<1." ^ zeros ^ "1]", 1.0, "yes")]
    end

  val tests =
    Test.describe "formula/num_fmt" [
      Test.it "condition-numbers" testConditionNumbers,
      Test.it "builtins-and-date-check" testBuiltinsAndDateCheck,
      Test.it "real-and-decimal-formatting" testRealAndDecimalFormatting,
      Test.it "serial-dates-and-lotus-bug" testSerialDatesAndLotusBug
    ]
end

structure FormulaNumFmtTestsMain = Main (struct val name = "formula/num_fmt" val tests = FormulaNumFmtTests.tests end)
val () = FormulaNumFmtTestsMain.main ()
