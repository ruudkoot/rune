(* libraries: test/unit calendar stats/core *)
(* Unit tests for shared Formula library (ExcelA1 & OpenFormula dialects,
   canonical 0-based coordinates, A1<->R1C1, shift, referencedAreas,
   3 date epochs, error literals, and built-in spreadsheet functions). *)
structure FormulaTests =
struct
  val check = Expect.that

  fun testRefsAndDialects () =
    let
      val cr0 = Option.valOf (Formula.parseA1 "$B$12")
      val r1c1 = Formula.formatR1C1 {baseRow = 0, baseCol = 0} {row = 2, col = 3, rowAbs = false, colAbs = false}
      val back = Option.valOf (Formula.parseR1C1 {baseRow = 0, baseCol = 0} r1c1)
      val shifted = Formula.toString Formula.ExcelA1 (Formula.shift {dRow = 2, dCol = 1} (Formula.parse Formula.ExcelA1 "SUM($A$1:A2)+B1"))
      val ofStr = Formula.toString Formula.OpenFormula (Formula.parse Formula.ExcelA1 "SUM(A1:A3, 5)")
      val areas = Formula.referencedAreas (Formula.parse Formula.ExcelA1 "A1+SUM(B2:D4)")
    in
      check ("colToLetters / lettersToCol roundtrip",
             Formula.colToLetters 0 = "A" andalso Formula.colToLetters 26 = "AA"
             andalso Formula.colToLetters 16383 = "XFD"
             andalso Formula.lettersToCol "XFD" = SOME 16383
             andalso not (isSome (Formula.lettersToCol "")));
      check ("parseA1 / formatA1 absolute",
             #row cr0 = 11 andalso #col cr0 = 1 andalso #rowAbs cr0 andalso #colAbs cr0
             andalso Formula.formatA1 cr0 = "$B$12");
      check ("R1C1 roundtrip",
             #row back = 2 andalso #col back = 3 andalso r1c1 = "R[2]C[3]");
      check ("shift preserves $A$1 and offsets relative",
             shifted = "SUM($A$1:B4)+C3");
      check ("ExcelA1 -> OpenFormula conversion",
             ofStr = "of:=SUM([.A1:.A3];5)");
      check ("referencedAreas extracts cells & ranges",
             length areas = 2)
    end

  fun testDateEpochs () =
    let
      val d = CivilDate.fromYmd {year = 2025, month = 1, day = 1}
      val s1900 = Formula.dateToSerial Formula.EpochExcel1900 d
      val s1904 = Formula.dateToSerial Formula.EpochExcel1904 d
      val sOdf  = Formula.dateToSerial Formula.odfDefaultEpoch d
      val lotusDay = CivilDate.fromYmd {year = 1900, month = 2, day = 28}
    in
      check ("EpochExcel1900 2025-01-01 roundtrip = 45658",
             Real.abs (s1900 - 45658.0) < 1e~9 andalso Formula.serialToDate Formula.EpochExcel1900 s1900 = d);
      check ("EpochExcel1904 1462-day offset",
             Real.abs ((s1900 - s1904) - 1462.0) < 1e~9 andalso Formula.serialToDate Formula.EpochExcel1904 s1904 = d);
      check ("EpochNullDate (1899-12-30) matches OpenFormula",
             Formula.serialToDate Formula.odfDefaultEpoch sOdf = d);
      check ("EpochExcel1900 before Lotus bug day",
             Formula.serialToDate Formula.EpochExcel1900 59.0 = lotusDay)
    end

  fun approx (expected : real, v : Formula.value) : bool =
    case v of Formula.VNum r => Real.abs (r - expected) < 1e~5 | _ => false

  fun testEvalBuiltinsAndErrors () =
    let
      fun cellAt (_, r, c) =
        case (r, c) of
          (0, 0) => Formula.VNum 10.0
        | (1, 0) => Formula.VNum 20.0
        | (2, 0) => Formula.VNum 30.0
        | (0, 1) => Formula.VStr "Alpha"
        | (1, 1) => Formula.VStr "Beta"
        | (2, 1) => Formula.VStr "Gamma"
        | _ => Formula.VEmpty
      val env : Formula.eval_env = {
        currentSheet = "Sheet1",
        currentCell = {row = 0, col = 0},
        dateEpoch = Formula.EpochExcel1900,
        resolveCell = cellAt,
        resolveName = (fn (_, nm) => if nm = "TAX" then SOME (Formula.ENum 0.1) else NONE),
        resolveStructRef = (fn _ => SOME (Formula.VNum 42.0))
      }
      fun ev s = Formula.eval env (Formula.parse Formula.ExcelA1 s)
      val syntaxCaught =
        (ignore (Formula.parse Formula.ExcelA1 "SUM((1, 2)"); false)
        handle Formula.FormulaError _ => true
    in
      check ("SUM / AVERAGE / MIN / MAX / COUNT",
             approx (60.0, ev "SUM(A1:A3)")
             andalso approx (20.0, ev "AVERAGE(A1:A3)")
             andalso approx (10.0, ev "MIN(A1:A3)")
             andalso approx (30.0, ev "MAX(A1:A3)")
             andalso approx (3.0, ev "COUNT(A1:A3)"));
      check ("IF / AND / OR / NOT / IFERROR",
             (case ev "IF(AND(A1>5, OR(A2=20, NOT(FALSE))), \"OK\", \"NO\")" of Formula.VStr "OK" => true | _ => false)
             andalso approx (99.0, ev "IFERROR(1/0, 99)"));
      check ("VLOOKUP / INDEX / MATCH",
             approx (20.0, ev "INDEX(A1:A3, 2, 1)")
             andalso approx (2.0, ev "MATCH(20, A1:A3, 0)"));
      check ("TEXT / CONCAT / LEN / LEFT / MID / TRIM",
             (case ev "CONCAT(LEFT(\"Hello\", 2), \"-\", MID(TRIM(\"  Rune  \"), 2, 3))" of Formula.VStr "He-une" => true | _ => false)
             andalso approx (4.0, ev "LEN(\"test\")"));
      check ("ROUND / SQRT / POWER / ABS / MOD / PI",
             approx (3.14, ev "ROUND(PI(), 2)")
             andalso approx (5.0, ev "SQRT(POWER(3, 2) + POWER(4, 2))")
             andalso approx (2.0, ev "MOD(ABS(-17), 5)"));
      check ("PMT / NPV",
             approx (~53.0766387, ev "PMT(0.05/12, 12, 620)")
             andalso approx (181.8181818, ev "NPV(0.1, 200)"));
      check ("Named ref & errors",
             approx (0.1, ev "TAX")
             andalso (case ev "1/0" of Formula.VErr Formula.ErrDiv0 => true | _ => false)
             andalso Formula.errorToString Formula.ErrDiv0 = "#DIV/0!"
             andalso syntaxCaught)
    end

  fun testB43AndB10Bounds () =
    let
      val env : Formula.eval_env = {
        currentSheet = "Sheet1",
        currentCell = {row = 0, col = 0},
        dateEpoch = Formula.EpochExcel1900,
        resolveCell = (fn _ => Formula.VEmpty),
        resolveName = (fn (_, nm) =>
          if nm = "FOO" then SOME (Formula.EBinary ("+", Formula.EName {sheet = NONE, name = "FOO"}, Formula.ENum 1.0))
          else if nm = "A" then SOME (Formula.EName {sheet = NONE, name = "B"})
          else if nm = "B" then SOME (Formula.EName {sheet = NONE, name = "A"})
          else NONE),
        resolveStructRef = (fn _ => NONE)
      }
      val fullGridSum = Formula.eval env (Formula.parse Formula.ExcelA1 "SUM(A1:XFD1048576)")
      fun mkDeep 0 acc = acc
        | mkDeep n acc = mkDeep (n - 1) ("(" ^ acc ^ "+1)")
      val deepExpr = mkDeep 300 "0"
      val deepCaught =
        (ignore (Formula.parse Formula.ExcelA1 deepExpr); false)
        handle Formula.FormulaError _ => true
      val cyclicDirect = Formula.eval env (Formula.parse Formula.ExcelA1 "FOO")
      val cyclicMutual = Formula.eval env (Formula.parse Formula.ExcelA1 "A")
      val okChain = Formula.parse Formula.ExcelA1 (mkDeep 50 "1")
      fun isErrV src =
        (case Formula.eval env (Formula.parse Formula.ExcelA1 src) of
           Formula.VErr _ => true
         | _ => false)
        handle _ => false
    in
      check ("B43: full Excel grid SUM(A1:XFD1048576) returns #NUM! without overflow",
             (case fullGridSum of Formula.VErr Formula.ErrNum => true | _ => false));
      check ("B10: >256 paren nesting raises FormulaError cleanly", deepCaught);
      check ("B10: direct cyclic EName returns #REF!",
             (case cyclicDirect of Formula.VErr Formula.ErrRef => true | _ => false));
      check ("B10: mutual cyclic EName returns #REF!",
             (case cyclicMutual of Formula.VErr Formula.ErrRef => true | _ => false));
      check ("B10: moderate nesting still parses & evaluates",
             approx (51.0, Formula.eval env okChain));
      check ("huge float args to trunc/floor builtins return VErr without Overflow",
             List.all isErrV [
               "ROUND(1.5, 1e30)", "TRUNC(1.5, 1e30)", "ROUNDUP(1.5, 1e30)",
               "INDEX({1,2}, 1e30)", "LEFT(\"abc\", 1e30)", "RIGHT(\"abc\", 1e30)",
               "MID(\"abc\", 1e30, 1)", "DAYS(1e30, 0)", "CHOOSE(1e30, 1, 2)",
               "VLOOKUP(1, {1,2}, 1e30)", "MATCH(1, {1,2}, 1e30)"
             ])
    end

  fun testPrecedenceRefsAndSecurity () =
    let
      fun cellAt (_, r, c) =
        case (r, c) of
          (0, 0) => Formula.VNum 10.0
        | (1, 0) => Formula.VNum 20.0
        | (2, 0) => Formula.VNum 30.0
        | (0, 1) => Formula.VStr "Alpha"
        | (1, 1) => Formula.VStr "Beta"
        | (2, 1) => Formula.VStr "Gamma"
        | (1, 2) => Formula.VNum 5.0
        | (2, 2) => Formula.VNum 7.0
        | _ => Formula.VEmpty
      (* 35-level diamond EName DAG: NUM_0 = 1, NUM_{k} = NUM_{k-1} + NUM_{k-1} -> 2^35 *)
      (* 20-level string doubling bomb: STR_0 = "abcdefghij", STR_{k} = STR_{k-1} & STR_{k-1} -> #VALUE! *)
      fun resolveNm (_, nm) =
        if nm = "NUM_0" then SOME (Formula.ENum 1.0)
        else if String.isPrefix "NUM_" nm then
          (case Int.fromString (String.extract (nm, 4, NONE)) of
             SOME k =>
               if k >= 1 andalso k <= 35 then
                 let val prev = Formula.EName {sheet = NONE, name = "NUM_" ^ Int.toString (k - 1)}
                 in SOME (Formula.EBinary ("+", prev, prev)) end
               else NONE
           | NONE => NONE)
        else if nm = "STR_0" then SOME (Formula.EStr "abcdefghij")
        else if String.isPrefix "STR_" nm then
          (case Int.fromString (String.extract (nm, 4, NONE)) of
             SOME k =>
               if k >= 1 andalso k <= 25 then
                 let val prev = Formula.EName {sheet = NONE, name = "STR_" ^ Int.toString (k - 1)}
                 in SOME (Formula.EBinary ("&", prev, prev)) end
               else NONE
           | NONE => NONE)
        else NONE
      val env : Formula.eval_env = {
        currentSheet = "Sheet1",
        currentCell = {row = 0, col = 0},
        dateEpoch = Formula.EpochExcel1900,
        resolveCell = cellAt,
        resolveName = resolveNm,
        resolveStructRef = (fn _ => NONE)
      }
      fun ev s = Formula.eval env (Formula.parse Formula.ExcelA1 s)
      fun evOf s = Formula.eval env (Formula.parse Formula.OpenFormula s)
      fun isErr (expected, v) = case v of Formula.VErr e => e = expected | _ => false
      fun parseFails (dl, s) = (ignore (Formula.parse dl s); false) handle Formula.FormulaError _ => true
      val rowRangeAst = Formula.parse Formula.ExcelA1 "SUM(1:5)"
      val rowRangeOdf = Formula.toString Formula.OpenFormula rowRangeAst
      val colRangeOdf = Formula.toString Formula.OpenFormula (Formula.parse Formula.ExcelA1 "SUM(A:C)")
      val redosHay = CharVector.tabulate (400, fn _ => #"a")
      val redosPat = "*a*a*a*a*a*a*a*a*a*a*a*a*a*a*a*b"
      val deepPostfix = "1" ^ CharVector.tabulate (300, fn _ => #"%")
      val quotedSheetAst = Formula.parse Formula.ExcelA1 "'2025'!A1"
      val quotedSheetRt = Formula.toString Formula.ExcelA1 (Formula.parse Formula.ExcelA1 (Formula.toString Formula.ExcelA1 quotedSheetAst))
    in
      check ("Excel/OpenFormula precedence: -2^2 = 4, 2^3^2 = 64, 2^-3 = 0.125, -5% = -0.05",
             approx (4.0, ev "-2^2")
             andalso approx (64.0, ev "2^3^2")
             andalso approx (0.125, ev "2^-3")
             andalso approx (~0.05, ev "-5%")
             andalso approx (~0.02, ev "(-2)%"));
      check ("overflow-safe A1/R1C1/error parsing rejects huge/malformed inputs cleanly",
             not (isSome (Formula.parseA1 "A999999999999999999999999999999"))
             andalso not (isSome (Formula.parseA1 "A01"))
             andalso not (isSome (Formula.parseA1 "XFE1"))
             andalso isSome (Formula.parseA1 "XFD1048576")
             andalso not (isSome (Formula.parseA1 "A1048577"))
             andalso not (isSome (Formula.parseR1C1 {baseRow = 0, baseCol = 0} "R[9999999999999999999999]C1"))
             andalso not (isSome (Formula.parseR1C1 {baseRow = 0, baseCol = 0} "R[1abc]C1"))
             andalso not (isSome (Formula.parseError "Err:999999999999999999999999"))
             andalso not (isSome (Formula.parseError "Err:522foo"))
             andalso Formula.parseError "Err:522" = SOME (Formula.ErrCode 522));
      check ("RowRange, ColRange, quoted sheet, jagged array, malformed exponent, deep postfix",
             rowRangeOdf = "of:=SUM([.1:.5])"
             andalso Formula.toString Formula.OpenFormula (Formula.parse Formula.OpenFormula rowRangeOdf) = rowRangeOdf
             andalso Formula.toString Formula.OpenFormula (Formula.parse Formula.OpenFormula colRangeOdf) = colRangeOdf
             andalso quotedSheetRt = "'2025'!A1"
             andalso parseFails (Formula.ExcelA1, "{1,2;3}")
             andalso parseFails (Formula.ExcelA1, "1e+")
             andalso parseFails (Formula.ExcelA1, deepPostfix));
      check ("range intersection in ExcelA1 and OpenFormula, disjoint -> #NULL!",
             approx (30.0, ev "SUM(A:A 1:2)")
             andalso approx (12.0, ev "SUM(A1:C3 C2:C3)")
             andalso approx (12.0, evOf "of:=SUM([.A1:.C3]![.C2:.C3])")
             andalso isErr (Formula.ErrNull, ev "A1:A2 B1:B2"));
      check ("35-level diamond EName DAG memoized (2^35) and string doubling bomb capped",
             approx (34359738368.0, ev "NUM_35")
             andalso isErr (Formula.ErrValue, ev "STR_20"));
      check ("REPT / FACT / COMBIN overflow and OOM defenses",
             isErr (Formula.ErrValue, ev "REPT(\"x\", 1000000000)")
             andalso (case ev "REPT(\"ab\", 3)" of Formula.VStr "ababab" => true | _ => false)
             andalso (case ev "REPT(\"x\", 0)" of Formula.VStr "" => true | _ => false)
             andalso isErr (Formula.ErrValue, ev "REPT(\"x\", -1)")
             andalso approx (120.0, ev "FACT(5)")
             andalso isErr (Formula.ErrNum, ev "FACT(171)")
             andalso isErr (Formula.ErrNum, ev "FACT(-1)")
             andalso approx (120.0, ev "COMBIN(10, 3)")
             andalso isErr (Formula.ErrNum, ev "COMBIN(1000000000, 500000000)")
             andalso isErr (Formula.ErrNum, ev "COMBIN(1030, 515)"));
      check ("IEEE-754 non-finite -> #NUM!/#DIV/0!, strict VALUE, rounding halfway & extreme digits",
             isErr (Formula.ErrNum, ev "1e308*10")
             andalso isErr (Formula.ErrNum, ev "(-1)^0.5")
             andalso isErr (Formula.ErrDiv0, ev "0^-1")
             andalso isErr (Formula.ErrNum, ev "0^0")
             andalso isErr (Formula.ErrNum, ev "EXP(1000)")
             andalso isErr (Formula.ErrValue, ev "VALUE(\"nan\")")
             andalso isErr (Formula.ErrValue, ev "VALUE(\"inf\")")
             andalso isErr (Formula.ErrValue, ev "VALUE(\"12abc\")")
             andalso isErr (Formula.ErrValue, ev "VALUE(\"~5\")")
             andalso approx (0.25, ev "VALUE(\"25%\")")
             andalso approx (0.0, ev "ROUND(0.49999999999999994, 0)")
             andalso approx (1.0, ev "ROUND(0.5, 0)")
             andalso approx (~1.0, ev "ROUND(-0.5, 0)")
             andalso approx (1.5, ev "ROUND(1.5, 400)")
             andalso approx (0.0, ev "ROUND(1.5, -400)"));
      check ("ERROR.TYPE, short-circuiting, and error propagation without swallowing",
             approx (1.0, ev "ERROR.TYPE(#NULL!)")
             andalso approx (2.0, ev "ERROR.TYPE(1/0)")
             andalso approx (7.0, ev "ERROR.TYPE(NA())")
             andalso isErr (Formula.ErrNA, ev "ERROR.TYPE(42)")
             andalso approx (1.0, ev "IF(TRUE, 1, 1/0)")
             andalso isErr (Formula.ErrDiv0, ev "IFNA(1/0, 9)")
             andalso approx (9.0, ev "IFNA(NA(), 9)")
             andalso (case ev "ISERR(NA())" of Formula.VBool false => true | _ => false)
             andalso (case ev "ISERR(1/0)" of Formula.VBool true => true | _ => false)
             andalso isErr (Formula.ErrDiv0, ev "LEFT(\"abc\", 1/0)")
             andalso isErr (Formula.ErrDiv0, ev "DATE(1/0, 1, 1)")
             andalso isErr (Formula.ErrNA, ev "MID(\"abc\", NA(), 1)")
             andalso isErr (Formula.ErrDiv0, ev "VLOOKUP(1/0, A1:B3, 2, FALSE)")
             andalso isErr (Formula.ErrNum, ev "SUMIF(A1:XFD1048576, \">0\")")
             andalso isErr (Formula.ErrNum, ev "COUNTIF(A1:XFD1048576, \">0\")"));
      check ("cell-ref text skipping, scaled STDEV/VARP, Lotus DATE(1900,2,29), wildcards & linear ReDoS",
             approx (0.0, ev "SUM(B1)")
             andalso isErr (Formula.ErrValue, ev "SUM(\"Alpha\")")
             andalso approx (0.0, ev "COUNT(B1)")
             andalso approx (3.0, ev "COUNT(1, \"abc\", \"2\", TRUE)")
             andalso approx (4.0, ev "VARP(2, 4, 4, 4, 5, 5, 7, 9)")
             andalso (case ev "STDEVP(1e200, -1e200)" of Formula.VNum r => Real.isFinite r andalso r > 0.99e200 | _ => false)
             andalso approx (60.0, ev "DATE(1900, 2, 29)")
             andalso approx (60.0, ev "DATE(1900, 3, 0)")
             andalso approx (60.0, ev "DATE(1900, 1, 60)")
             andalso approx (1900.0, ev "YEAR(60)")
             andalso approx (2.0, ev "MONTH(60)")
             andalso approx (29.0, ev "DAY(60)")
             andalso isErr (Formula.ErrNum, ev "YEAR(-1)")
             andalso approx (1.0, ev "COUNTIF(B1:B3, \"a*\")")
             andalso approx (1.0, ev "COUNTIF(B1:B3, \"????\")")
             andalso approx (2.0, ev "COUNTIF(B1:B3, \"<>Beta\")")
             andalso approx (2.0, ev "COUNTIF(B1:B3, \">Alpha\")")
             andalso approx (1.0, ev "COUNTIF({\"a*b\",\"axb\"}, \"a~*b\")")
             andalso (case ev "VLOOKUP(\"b*\", B1:B3, 1, FALSE)" of Formula.VStr "Beta" => true | _ => false)
             andalso approx (3.0, ev "MATCH(\"g*\", B1:B3, 0)")
             andalso approx (0.0, ev ("COUNTIF(\"" ^ redosHay ^ "\", \"" ^ redosPat ^ "\")"))
             andalso approx (20.0, ev "INDEX({10,20,30}, 2)")
             andalso approx (2.0, ev "HLOOKUP(20, {10,20,30;1,2,3}, 2, FALSE)")
             andalso (case ev "TEXT(1234.5, \"#,##0.00\")" of Formula.VStr "1,234.50" => true | _ => false)
             andalso (case ev "TEXT(45658, \"yyyy-mm-dd\")" of Formula.VStr "2025-01-01" => true | _ => false)
             andalso approx (2.0, ev "FIND(\"b\", \"abB\")")
             andalso approx (2.0, ev "SEARCH(\"b\", \"aBB\")")
             andalso approx (3.0, ev "SEARCH(\"a?c\", \"xxAbC\")")
             andalso (case ev "SUBSTITUTE(\"a-b-a\", \"a\", \"X\", 2)" of Formula.VStr "a-b-X" => true | _ => false))
    end

  val tests =
    Test.describe "formula/core" [
      Test.it "refs-and-dialects" testRefsAndDialects,
      Test.it "date-epochs" testDateEpochs,
      Test.it "eval-builtins-and-errors" testEvalBuiltinsAndErrors,
      Test.it "b43-b10-bounds" testB43AndB10Bounds,
      Test.it "precedence-refs-and-security" testPrecedenceRefsAndSecurity
    ]
end

structure FormulaTestsMain = Main (struct val name = "formula/core" val tests = FormulaTests.tests end)
val () = FormulaTestsMain.main ()
