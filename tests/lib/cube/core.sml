(* libraries: test/unit collections pretty json calendar rational relation cube *)
(* Black-box unit tests for lib/cube core value, schema, and CellSet modules:
   CubeVal, CubeSchema, and CellSet. *)
structure CubeCoreTest =
struct
  val check = Expect.that

  fun approx (a : real, b : real) : bool =
    Real.abs (a - b) <= 1.0E~9 * Real.max (1.0, Real.max (Real.abs a, Real.abs b))

  fun optApprox (NONE, NONE) = true
    | optApprox (SOME a, SOME b) = approx (a, b)
    | optApprox _ = false

  fun vecToList v = Vector.foldr (op ::) [] v

  fun rat (n : int, d : int) : Rational.t =
    Rational.make (IntInf.fromInt n, IntInf.fromInt d)

  fun testCubeValBasics () =
    let
      val lim = CubeVal.defaultLimits
      val d0 = CivilDate.fromYmd {year = 2026, month = 4, day = 15}
      val qHalf = rat (1, 2)
      val qThree = Rational.fromInt 3
      val iThree = Int64.fromInt 3
      val rThree = 3.0
      val negZero = ~0.0
      val posZero = 0.0
      val negInf = ~1.0 / 0.0
      val posInf = 1.0 / 0.0
      val nanV = 0.0 / 0.0

      val errs = [
        (CubeVal.DivByZero, "#DIV/0!"),
        (CubeVal.Cycle "A", "#CYCLE!"),
        (CubeVal.TypeError "t", "#VALUE!"),
        (CubeVal.Overflow, "#NUM!"),
        (CubeVal.SecurityDenied, "#N/A"),
        (CubeVal.LimitExceeded "lim", "#LIMIT!"),
        (CubeVal.EvalError "e", "#ERR!")
      ]
    in
      check ("defaultLimits match 16 MiB bounded-heap contract",
             #maxCells lim = 1000000
             andalso #maxAxisTuples lim = 100000
             andalso #maxRecursionDepth lim = 64
             andalso #maxSetSize lim = 250000
             andalso #maxCuboidBytes lim = 8 * 1024 * 1024
             andalso #maxWritebackLeaves lim = 100000
             andalso #maxSchemaBytes lim = 16 * 1024 * 1024
             andalso #maxXmlDepth lim = 128);

      check ("predicates isEmpty / isError / isNumeric",
             CubeVal.isEmpty CubeVal.Empty
             andalso not (CubeVal.isEmpty (CubeVal.VInt64 0))
             andalso CubeVal.isError (CubeVal.VError CubeVal.DivByZero)
             andalso not (CubeVal.isError CubeVal.Empty)
             andalso CubeVal.isNumeric (CubeVal.VReal 1.5)
             andalso CubeVal.isNumeric (CubeVal.VRational qHalf)
             andalso CubeVal.isNumeric (CubeVal.VInt64 iThree)
             andalso not (CubeVal.isNumeric CubeVal.Empty)
             andalso not (CubeVal.isNumeric (CubeVal.VBool true))
             andalso not (CubeVal.isNumeric (CubeVal.VString "3"))
             andalso not (CubeVal.isNumeric (CubeVal.VDate d0))
             andalso not (CubeVal.isNumeric (CubeVal.VError CubeVal.Overflow)));

      check ("conversions toRealOpt / toRationalOpt / toIntOpt / toBoolOpt / toString",
             optApprox (CubeVal.toRealOpt (CubeVal.VReal 2.5), SOME 2.5)
             andalso optApprox (CubeVal.toRealOpt (CubeVal.VRational qHalf), SOME 0.5)
             andalso optApprox (CubeVal.toRealOpt (CubeVal.VInt64 iThree), SOME 3.0)
             andalso not (Option.isSome (CubeVal.toRealOpt CubeVal.Empty))
             andalso not (Option.isSome (CubeVal.toRealOpt (CubeVal.VError CubeVal.DivByZero)))
             andalso CubeVal.toRationalOpt (CubeVal.VRational qHalf) = SOME qHalf
             andalso CubeVal.toRationalOpt (CubeVal.VInt64 iThree) = SOME qThree
             andalso CubeVal.toRationalOpt (CubeVal.VReal 0.5) = SOME qHalf
             andalso CubeVal.toRationalOpt (CubeVal.VReal nanV) = NONE
             andalso CubeVal.toIntOpt (CubeVal.VInt64 iThree) = SOME 3
             andalso CubeVal.toIntOpt (CubeVal.VRational qThree) = SOME 3
             andalso CubeVal.toIntOpt (CubeVal.VRational qHalf) = NONE
             andalso CubeVal.toBoolOpt (CubeVal.VBool false) = SOME false
             andalso CubeVal.toBoolOpt (CubeVal.VInt64 0) = SOME false
             andalso CubeVal.toBoolOpt (CubeVal.VInt64 7) = SOME true
             andalso CubeVal.toBoolOpt (CubeVal.VRational Rational.zero) = SOME false
             andalso CubeVal.toBoolOpt (CubeVal.VRational qHalf) = SOME true
             andalso CubeVal.toBoolOpt (CubeVal.VReal 0.0) = SOME false
             andalso CubeVal.toBoolOpt (CubeVal.VReal nanV) = NONE
             andalso CubeVal.toString CubeVal.Empty = ""
             andalso CubeVal.toString (CubeVal.VDate d0) = "2026-04-15"
             andalso CubeVal.toString (CubeVal.VRational qHalf) = "1/2"
             andalso CubeVal.toString (CubeVal.VInt64 (Int64.fromInt ~42)) = "-42");

      check ("errorTag for all cell_error constructors",
             List.all (fn (e, tag) =>
               CubeVal.errorTag e = tag
               andalso CubeVal.toString (CubeVal.VError e) = tag) errs);

      check ("total compare order and numeric cross-type equal",
             CubeVal.compare (CubeVal.Empty, CubeVal.VBool false) = LESS
             andalso CubeVal.compare (CubeVal.VBool true, CubeVal.VInt64 (Int64.fromInt ~100)) = LESS
             andalso CubeVal.compare (CubeVal.VInt64 iThree, CubeVal.VRational qHalf) = LESS
             andalso CubeVal.compare (CubeVal.VRational qHalf, CubeVal.VReal negInf) = LESS
             andalso CubeVal.compare (CubeVal.VReal negInf, CubeVal.VReal negZero) = LESS
             andalso CubeVal.compare (CubeVal.VReal negZero, CubeVal.VReal posZero) = EQUAL
             andalso CubeVal.compare (CubeVal.VReal posZero, CubeVal.VReal posInf) = LESS
             andalso CubeVal.compare (CubeVal.VReal posInf, CubeVal.VReal nanV) = LESS
             andalso CubeVal.compare (CubeVal.VReal nanV, CubeVal.VDate d0) = LESS
             andalso CubeVal.compare (CubeVal.VDate d0, CubeVal.VString "a") = LESS
             andalso CubeVal.compare (CubeVal.VString "z", CubeVal.VError CubeVal.DivByZero) = LESS
             andalso CubeVal.equal (CubeVal.Empty, CubeVal.Empty)
             andalso not (CubeVal.equal (CubeVal.Empty, CubeVal.VInt64 0))
             andalso CubeVal.equal (CubeVal.VInt64 iThree, CubeVal.VRational qThree)
             andalso CubeVal.equal (CubeVal.VInt64 iThree, CubeVal.VReal rThree)
             andalso CubeVal.equal (CubeVal.VRational qHalf, CubeVal.VReal 0.5)
             andalso not (CubeVal.equal (CubeVal.VReal nanV, CubeVal.VReal nanV)))
    end

  fun testCubeValArithmetic () =
    let
      val v2 = CubeVal.VInt64 2
      val v5 = CubeVal.VInt64 5
      val v0 = CubeVal.VInt64 0
      val q13 = CubeVal.VRational (rat (1, 3))
      val q23 = CubeVal.VRational (rat (2, 3))
      val r15 = CubeVal.VReal 1.5
      val errDiv = CubeVal.VError CubeVal.DivByZero
      val errNum = CubeVal.VError CubeVal.Overflow
    in
      check ("MDX Empty arithmetic semantics",
             CubeVal.isEmpty (CubeVal.add (CubeVal.Empty, CubeVal.Empty))
             andalso CubeVal.equal (CubeVal.add (CubeVal.Empty, v5), v5)
             andalso CubeVal.equal (CubeVal.add (v5, CubeVal.Empty), v5)
             andalso CubeVal.isEmpty (CubeVal.sub (CubeVal.Empty, CubeVal.Empty))
             andalso CubeVal.equal (CubeVal.sub (CubeVal.Empty, v5), CubeVal.VInt64 (Int64.fromInt ~5))
             andalso CubeVal.equal (CubeVal.sub (v5, CubeVal.Empty), v5)
             andalso CubeVal.isEmpty (CubeVal.mul (CubeVal.Empty, v5))
             andalso CubeVal.isEmpty (CubeVal.mul (v5, CubeVal.Empty))
             andalso CubeVal.isEmpty (CubeVal.divide (CubeVal.Empty, v5))
             andalso CubeVal.isEmpty (CubeVal.divide (v5, CubeVal.Empty))
             andalso CubeVal.isEmpty (CubeVal.divide (CubeVal.Empty, v0))
             andalso CubeVal.isEmpty (CubeVal.neg CubeVal.Empty)
             andalso CubeVal.equal (CubeVal.coalesceEmpty (CubeVal.Empty, v5), v5)
             andalso CubeVal.equal (CubeVal.coalesceEmpty (v0, v5), v0));

      check ("exact Rational promotion and Real coercion",
             CubeVal.compare (CubeVal.add (q13, q23), CubeVal.VRational Rational.one) = EQUAL
             andalso CubeVal.compare (CubeVal.add (q13, v2), CubeVal.VRational (rat (7, 3))) = EQUAL
             andalso CubeVal.compare (CubeVal.divide (CubeVal.VInt64 1, CubeVal.VInt64 3), q13) = EQUAL
             andalso (case CubeVal.add (q13, r15) of CubeVal.VReal r => approx (r, 1.0 / 3.0 + 1.5) | _ => false)
             andalso (case CubeVal.mul (v2, r15) of CubeVal.VReal r => approx (r, 3.0) | _ => false));

      check ("VError propagation and DivByZero",
             CubeVal.compare (CubeVal.divide (v5, v0), errDiv) = EQUAL
             andalso CubeVal.compare (CubeVal.divide (q13, CubeVal.VRational Rational.zero), errDiv) = EQUAL
             andalso CubeVal.compare (CubeVal.divide (r15, CubeVal.VReal 0.0), errDiv) = EQUAL
             andalso CubeVal.compare (CubeVal.add (errDiv, errNum), errDiv) = EQUAL
             andalso CubeVal.compare (CubeVal.add (v5, errNum), errNum) = EQUAL
             andalso CubeVal.compare (CubeVal.sub (errDiv, CubeVal.Empty), errDiv) = EQUAL
             andalso CubeVal.compare (CubeVal.mul (CubeVal.Empty, errNum), errNum) = EQUAL
             andalso CubeVal.compare (CubeVal.divide (CubeVal.Empty, errNum), errNum) = EQUAL
             andalso CubeVal.compare (CubeVal.neg errNum, errNum) = EQUAL
             andalso CubeVal.compare (CubeVal.coalesceEmpty (errDiv, v5), errDiv) = EQUAL)
    end

  fun testFormatString () =
    let
      val d0 = CivilDate.fromYmd {year = 2026, month = 2, day = 9}
      val fourSec = CubeVal.parseFormat "#,##0.00;(#,##0.00);\"-\";\"N/A\""
      val bigExact = CubeVal.VRational (Rational.make (Option.valOf (IntInf.fromString "1000000000000000001"), IntInf.fromInt 100))
      val halfCent = CubeVal.VRational (rat (1, 200))
      val negHalfCent = CubeVal.VRational (rat (~1, 200))
      val oneEighth = CubeVal.VRational (rat (1, 8))
      val twoThirds = CubeVal.VRational (rat (2, 3))
    in
      check ("FORMAT_STRING presets (case-insensitive)",
             CubeVal.formatWithString "standard" (CubeVal.VInt64 1234) = "1,234.00"
             andalso CubeVal.formatWithString "Currency" (CubeVal.VInt64 (Int64.fromInt ~42)) = "($42.00)"
             andalso CubeVal.formatWithString "CURRENCY" (CubeVal.VInt64 0) = "$0.00"
             andalso CubeVal.formatWithString "Fixed" (CubeVal.VInt64 7) = "7.00"
             andalso CubeVal.formatWithString "Percent" (CubeVal.VRational (rat (1, 4))) = "25.00%"
             andalso CubeVal.formatWithString "Scientific" (CubeVal.VInt64 1234) = "1.23E+03"
             andalso CubeVal.formatWithString "Yes/No" (CubeVal.VBool true) = "Yes"
             andalso CubeVal.formatWithString "yes/no" (CubeVal.VInt64 0) = "No"
             andalso CubeVal.formatWithString "True/False" (CubeVal.VInt64 5) = "True"
             andalso CubeVal.formatWithString "On/Off" (CubeVal.VBool false) = "Off"
             andalso CubeVal.formatWithString "Short Date" (CubeVal.VDate d0) = "2/9/2026"
             andalso CubeVal.formatWithString "ISO Date" (CubeVal.VDate d0) = "2026-02-09");

      check ("4-section custom pattern & literals/escapes/scaling",
             CubeVal.formatVal fourSec (CubeVal.VRational (rat (12345, 10))) = "1,234.50"
             andalso CubeVal.formatVal fourSec (CubeVal.VRational (rat (~12345, 10))) = "(1,234.50)"
             andalso CubeVal.formatVal fourSec (CubeVal.VInt64 0) = "-"
             andalso CubeVal.formatVal fourSec CubeVal.Empty = "N/A"
             andalso CubeVal.formatVal fourSec (CubeVal.VError CubeVal.DivByZero) = "#DIV/0!"
             andalso CubeVal.formatWithString "#,##0,\"K\"" (CubeVal.VInt64 2500000) = "2,500K"
             andalso CubeVal.formatWithString "\"USD \"\\##0.0" (CubeVal.VRational (rat (9, 2))) = "USD #4.5"
             andalso CubeVal.formatWithString "yyyy-mm-dd" (CubeVal.VDate d0) = "2026-02-09");

      check ("exact IntInf-scaled Rational.t rounding (no penny drift)",
             CubeVal.formatWithString "0.00" halfCent = "0.01"
             andalso CubeVal.formatWithString "0.00" negHalfCent = "-0.01"
             andalso CubeVal.formatWithString "0.00" oneEighth = "0.13"
             andalso CubeVal.formatWithString "0.000" twoThirds = "0.667"
             andalso CubeVal.formatWithString "0.00" bigExact = "10000000000000000.01");

      check ("FormulaNumFmt scaling, conditions, @ text slot, and dates",
             CubeVal.formatWithString "0," (CubeVal.VInt64 2500000) = "2500"
             andalso CubeVal.formatWithString "\"Value: \"@" (CubeVal.VString "abc") = "Value: abc"
             andalso CubeVal.formatWithString "\"Value: \"@" (CubeVal.VInt64 42) = "Value: 42"
             andalso CubeVal.formatWithString "yyyy/mm/dd" (CubeVal.VDate d0) = "2026/02/09"
             andalso CubeVal.formatWithString "0.00" (CubeVal.VReal 1.25) = "1.25");

      Expect.raises ("unterminated quote raises FormatError",
        fn CubeVal.FormatError _ => true | _ => false,
        fn () => ignore (CubeVal.parseFormat "\"abc"));
      Expect.raises ("trailing backslash raises FormatError",
        fn CubeVal.FormatError _ => true | _ => false,
        fn () => ignore (CubeVal.parseFormat "0.00\\"));
      Expect.raises ("more than 4 sections raises FormatError",
        fn CubeVal.FormatError _ => true | _ => false,
        fn () => ignore (CubeVal.parseFormat "0;0;0;0;0"));
      Expect.raises ("multiple decimal points raises FormatError",
        fn CubeVal.FormatError _ => true | _ => false,
        fn () => ignore (CubeVal.parseFormat "0.0.0"));
      Expect.raises ("exponent without digits raises FormatError",
        fn CubeVal.FormatError _ => true | _ => false,
        fn () => ignore (CubeVal.parseFormat "0.0E+"))
    end

  fun testCubeSchema () =
    let
      val mSales =
        CubeSchema.withFormat ("Currency",
          CubeSchema.rationalMeasure {name = "Sales", sourceCol = "sales", aggKind = CubeSchema.AggSum})
      val mUnits = CubeSchema.measure {name = "Units", sourceCol = "units", aggKind = CubeSchema.AggCount}
      val mBal =
        CubeSchema.withTimeDim ("Date",
          CubeSchema.measure {name = "ClosingBal", sourceCol = "bal", aggKind = CubeSchema.AggLastNonEmpty})
      val dDate = CubeSchema.dimUsage {roleName = "Date", dimName = "Date", factKeyCol = "date_id", dimKeyCol = "date_id"}
      val dStore = CubeSchema.dimUsage {roleName = "Store", dimName = "Store", factKeyCol = "store_id", dimKeyCol = "store_id"}
      val dProd = CubeSchema.dimUsage {roleName = "Product", dimName = "Product", factKeyCol = "prod_id", dimKeyCol = "prod_id"}

      val sc = CubeSchema.starCube {
        name = "Retail",
        factTable = "fact_sales",
        dims = [dDate, dStore],
        measures = [mSales, mUnits, mBal]
      }

      val mg1 : CubeSchema.measure_group = {
        name = "SalesMG",
        factTable = "fact_sales",
        dimUsages = [dDate, dStore],
        measures = [mSales],
        ignoreUnrelatedDims = true
      }
      val mg2 : CubeSchema.measure_group = {
        name = "InvMG",
        factTable = "fact_inv",
        dimUsages = [dDate, dProd],
        measures = [mBal],
        ignoreUnrelatedDims = false
      }
      val vc = CubeSchema.virtualCube {
        name = "Enterprise",
        measureGroups = [mg1, mg2],
        calcMembers = [{
          uniqueName = "[Measures].[SalesPerUnit]",
          formulaMdx = "[Measures].[Sales] / 2",
          solveOrder = 1,
          formatString = SOME "0.00",
          visible = true
        }],
        namedSets = [{name = "AllStores", formulaMdx = "[Store].[Store].Members"}]
      }

      (* Live check of ignoreUnrelatedDims true vs false on virtualCube *)
      val cDateKey = RelCol.int "date_id"
      val cDateName = RelCol.string "date_name"
      val cStoreKey = RelCol.int "store_id"
      val cStoreName = RelCol.string "store_name"
      val cProdKey = RelCol.int "prod_id"
      val cProdName = RelCol.string "prod_name"
      val cSalesCol = RelCol.rational "sales"
      val cBalCol = RelCol.real "bal"

      val tDate = Rel.fromColumns [RelCol.fromList cDateKey [1], RelCol.fromList cDateName ["2026-01-01"]]
      val tStore = Rel.fromColumns [RelCol.fromList cStoreKey [10], RelCol.fromList cStoreName ["NYC"]]
      val tProd = Rel.fromColumns [RelCol.fromList cProdKey [100], RelCol.fromList cProdName ["Widget"]]

      val hDate = CubeDim.buildBalanced {
        dimName = "Date", hierName = "Date", hasAll = true, allCaption = "All",
        levels = [{name = "Day", keyCol = RelCol.any cDateKey, nameCol = SOME (RelCol.any cDateName),
                   orderByCol = NONE, propCols = [], timeRole = CubeDim.TimeDays, hideEmpty = false}],
        table = tDate
      }
      val dDateDim = CubeDim.makeDimension {name = "Date", keyCol = RelCol.any cDateKey, hierarchies = [hDate], sourceTable = SOME tDate}
      val hStore = CubeDim.buildBalanced {
        dimName = "Store", hierName = "Store", hasAll = true, allCaption = "All",
        levels = [{name = "Store", keyCol = RelCol.any cStoreKey, nameCol = SOME (RelCol.any cStoreName),
                   orderByCol = NONE, propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}],
        table = tStore
      }
      val dStoreDim = CubeDim.makeDimension {name = "Store", keyCol = RelCol.any cStoreKey, hierarchies = [hStore], sourceTable = SOME tStore}
      val hProd = CubeDim.buildBalanced {
        dimName = "Product", hierName = "Product", hasAll = true, allCaption = "All",
        levels = [{name = "Product", keyCol = RelCol.any cProdKey, nameCol = SOME (RelCol.any cProdName),
                   orderByCol = NONE, propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}],
        table = tProd
      }
      val dProdDim = CubeDim.makeDimension {name = "Product", keyCol = RelCol.any cProdKey, hierarchies = [hProd], sourceTable = SOME tProd}

      val fSales = Rel.fromColumns [RelCol.fromList cDateKey [1], RelCol.fromList cStoreKey [10], RelCol.fromList cSalesCol [rat (250, 1)]]
      val fInv = Rel.fromColumns [RelCol.fromList cDateKey [1], RelCol.fromList cProdKey [100], RelCol.fromList cBalCol [40.0]]

      val liveVc = Cube.build {
        schema = vc,
        dimensions = [dDateDim, dStoreDim, dProdDim],
        facts = [("SalesMG", Cube.FactRel fSales), ("InvMG", Cube.FactRel fInv)]
      }
      val csIgnTrue = Cube.executeMdx liveVc "SELECT {[Measures].[Sales]} ON COLUMNS, {[Product].[Product].[Widget]} ON ROWS FROM [Enterprise]"
      val csIgnFalse = Cube.executeMdx liveVc "SELECT {[Measures].[ClosingBal]} ON COLUMNS, {[Store].[Store].[NYC]} ON ROWS FROM [Enterprise]"

      (* Invalid schema cases *)
      val badEmptyName = CubeSchema.starCube {name = "  ", factTable = "f", dims = [], measures = [mUnits]}
      val badNoMg : CubeSchema.cube_def = {
        name = "NoMG", description = "", measureGroups = [], calcMembers = [],
        namedSets = [], mdxScript = NONE, perspectives = [], defaultMeasure = NONE, defaultDialect = CubeSchema.DialectSsas
      }
      val badDupMeas = CubeSchema.virtualCube {
        name = "DupM",
        measureGroups = [mg1, {name = "SalesMG2", factTable = "f2", dimUsages = [dDate], measures = [mSales], ignoreUnrelatedDims = false}],
        calcMembers = [], namedSets = []
      }
      val badSemi = CubeSchema.starCube {
        name = "BadSemi", factTable = "f", dims = [dStore],
        measures = [CubeSchema.withTimeDim ("MissingDim", CubeSchema.measure {name = "Bal", sourceCol = "b", aggKind = CubeSchema.AggFirstChild})]
      }
      val badAcct = CubeSchema.starCube {
        name = "BadAcct", factTable = "f", dims = [dDate],
        measures = [CubeSchema.withTimeDim ("Date", CubeSchema.measure {name = "Acc", sourceCol = "a", aggKind = CubeSchema.AggByAccount (fn _ => CubeSchema.AggSum)})]
      }
    in
      check ("starCube / virtualCube / validate / allMeasures / allDimRoles",
             CubeSchema.validate sc = []
             andalso CubeSchema.validate vc = []
             andalso List.length (CubeSchema.allMeasures vc) = 2
             andalso CubeSchema.allDimRoles vc = ["Date", "Store", "Product"]
             andalso #precision mSales = CubeSchema.PrecRational
             andalso #formatString mSales = SOME "Currency"
             andalso #timeDim mBal = SOME "Date");
      CubeSchema.validateOrRaise sc;
      CubeSchema.validateOrRaise vc;

      check ("isAdditive & isSemiAdditive classification",
             CubeSchema.isAdditive CubeSchema.AggSum
             andalso CubeSchema.isAdditive CubeSchema.AggCount
             andalso CubeSchema.isAdditive CubeSchema.AggMin
             andalso CubeSchema.isAdditive CubeSchema.AggMax
             andalso not (CubeSchema.isAdditive CubeSchema.AggAvg)
             andalso not (CubeSchema.isAdditive CubeSchema.AggDistinctCount)
             andalso not (CubeSchema.isAdditive CubeSchema.AggLastNonEmpty)
             andalso CubeSchema.isSemiAdditive CubeSchema.AggFirstChild
             andalso CubeSchema.isSemiAdditive CubeSchema.AggLastChild
             andalso CubeSchema.isSemiAdditive CubeSchema.AggFirstNonEmpty
             andalso CubeSchema.isSemiAdditive CubeSchema.AggLastNonEmpty
             andalso CubeSchema.isSemiAdditive CubeSchema.AggAvgOfChildren
             andalso CubeSchema.isSemiAdditive (CubeSchema.AggByAccount (fn _ => CubeSchema.AggSum))
             andalso not (CubeSchema.isSemiAdditive CubeSchema.AggSum));

      check ("virtualCube ignoreUnrelatedDims true repeats total, false yields Empty",
             CubeVal.equal (CellSet.valueAt (csIgnTrue, [0, 0]), CubeVal.VRational (rat (250, 1)))
             andalso CubeVal.isEmpty (CellSet.valueAt (csIgnFalse, [0, 0])));

      check ("validate detects malformed schemas",
             not (List.null (CubeSchema.validate badEmptyName))
             andalso not (List.null (CubeSchema.validate badNoMg))
             andalso not (List.null (CubeSchema.validate badDupMeas))
             andalso not (List.null (CubeSchema.validate badSemi))
             andalso not (List.null (CubeSchema.validate badAcct)));

      Expect.raises ("validateOrRaise raises SchemaError on invalid schema",
        fn CubeSchema.SchemaError _ => true | _ => false,
        fn () => CubeSchema.validateOrRaise badDupMeas)
    end

  fun testCellSet () =
    let
      val cK = RelCol.int "k"
      val cN = RelCol.string "n"
      val tbl = Rel.fromColumns [RelCol.fromList cK [1, 2], RelCol.fromList cN ["A", "B"]]
      val h = CubeDim.buildBalanced {
        dimName = "Store", hierName = "Store", hasAll = true, allCaption = "All",
        levels = [{name = "Store", keyCol = RelCol.any cK, nameCol = SOME (RelCol.any cN),
                   orderByCol = NONE, propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}],
        table = tbl
      }
      val mA = CubeDim.memberById (h, 1)
      val mB = CubeDim.memberById (h, 2)
      val mAll = CubeDim.memberById (h, 0)

      val zeroStats : CellSet.exec_stats = {
        molapHits = 1, rolapRelBatches = 0, rolapSqliteBatches = 0,
        sqliteRowsFetched = 0, calcPasses = 2, cellsEvaluated = 4,
        cellsNonEmpty = 3, pushedSqls = []
      }

      (* 0D scalar CellSet *)
      val cs0 = CellSet.make {
        cubeName = "ScalarCube",
        slicer = [mAll],
        axes = Vector.fromList [],
        cells = Vector.fromList [{
          ordinal = 0, coords = [], value = CubeVal.VInt64 99,
          formatted = "99", formatString = NONE, solveOrder = 0
        }],
        stats = zeroStats
      }
      val rel0 = CellSet.toRel cs0

      (* 1D CellSet *)
      val ax1 : CellSet.axis = {
        axisId = MdxAst.AxisColumns,
        hierarchies = ["[Store].[Store]"],
        positions = Vector.fromList [{ordinal = 0, members = [mA]}, {ordinal = 1, members = [mB]}]
      }
      val cs1 = CellSet.make {
        cubeName = "OneDCube",
        slicer = [],
        axes = Vector.fromList [ax1],
        cells = Vector.fromList [
          {ordinal = 0, coords = [0], value = CubeVal.VReal 10.5, formatted = "10.50", formatString = SOME "0.00", solveOrder = 0},
          {ordinal = 1, coords = [1], value = CubeVal.Empty, formatted = "", formatString = NONE, solveOrder = 0}
        ],
        stats = zeroStats
      }
      val rel1 = CellSet.toRel cs1

      (* 2D CellSet: 2 cols x 2 rows = 4 cells; ordinal = col + 2 * row *)
      val axCols : CellSet.axis = {
        axisId = MdxAst.AxisColumns,
        hierarchies = ["[Store].[Store]"],
        positions = Vector.fromList [{ordinal = 0, members = [mA]}, {ordinal = 1, members = [mB]}]
      }
      val axRows : CellSet.axis = {
        axisId = MdxAst.AxisRows,
        hierarchies = ["[Period].[Fiscal]"],
        positions = Vector.fromList [{ordinal = 0, members = [mA]}, {ordinal = 1, members = [mB]}]
      }
      val cs2 = CellSet.make {
        cubeName = "TwoDCube",
        slicer = [mAll],
        axes = Vector.fromList [axCols, axRows],
        cells = Vector.fromList [
          {ordinal = 0, coords = [0, 0], value = CubeVal.VInt64 10, formatted = "10", formatString = NONE, solveOrder = 0},
          {ordinal = 1, coords = [1, 0], value = CubeVal.Empty, formatted = "", formatString = NONE, solveOrder = 0},
          {ordinal = 2, coords = [0, 1], value = CubeVal.VError CubeVal.DivByZero, formatted = "#DIV/0!", formatString = NONE, solveOrder = 3},
          {ordinal = 3, coords = [1, 1], value = CubeVal.VRational (rat (5, 2)), formatted = "2.50", formatString = SOME "0.00", solveOrder = 1}
        ],
        stats = zeroStats
      }
      val rel2 = CellSet.toRel cs2
      val j2 = CellSet.toJson cs2
    in
      check ("0D CellSet and toRel",
             CellSet.axisCount cs0 = 0
             andalso CellSet.cellCount cs0 = 1
             andalso CellSet.nonEmptyCount cs0 = 1
             andalso CubeVal.equal (CellSet.valueAt (cs0, []), CubeVal.VInt64 99)
             andalso Rel.nrows rel0 = 1
             andalso Rel.colNames rel0 = ["value", "formatted", "value_str", "solve_order"]);

      check ("1D CellSet and nullable toRel",
             CellSet.axisCount cs1 = 1
             andalso CellSet.cellCount cs1 = 2
             andalso CellSet.nonEmptyCount cs1 = 1
             andalso Rel.nrows rel1 = 2
             andalso vecToList (Rel.getCol (RelCol.string "[Store].[Store]") rel1) = ["A", "B"]
             andalso (case vecToList (Rel.getColOpt (RelCol.real "value") rel1) of
                        [SOME v, NONE] => approx (v, 10.5)
                      | _ => false));

      check ("2D CellSet indexing, metadata, toRel, and toJson",
             CellSet.cubeName cs2 = "TwoDCube"
             andalso List.length (CellSet.slicer cs2) = 1
             andalso #axisId (CellSet.axisAt (cs2, 1)) = MdxAst.AxisRows
             andalso CellSet.cellCount cs2 = 4
             andalso CellSet.nonEmptyCount cs2 = 3
             andalso #ordinal (CellSet.cellAt (cs2, [0, 1])) = 2
             andalso CubeVal.compare (CellSet.valueAt (cs2, [0, 1]), CubeVal.VError CubeVal.DivByZero) = EQUAL
             andalso CubeVal.equal (#value (CellSet.cellByOrdinal (cs2, 3)), CubeVal.VRational (rat (5, 2)))
             andalso #molapHits (CellSet.stats cs2) = 1
             andalso Rel.nrows rel2 = 4
             andalso vecToList (Rel.getCol (RelCol.int "solve_order") rel2) = [0, 0, 3, 1]
             andalso vecToList (Rel.getCol (RelCol.string "value_str") rel2) = ["10", "", "#DIV/0!", "5/2"]
             andalso vecToList (Rel.getCol (RelCol.string "formatted") rel2) = ["10", "", "#DIV/0!", "2.50"]
             andalso (case Json.getField ("cubeName", j2) of SOME v => Json.toStringVal v = SOME "TwoDCube" | NONE => false)
             andalso (case Json.getField ("axes", j2) of SOME v => (case Json.toArray v of SOME xs => List.length xs = 2 | NONE => false) | NONE => false)
             andalso (case Json.getField ("cells", j2) of SOME v => (case Json.toArray v of SOME xs => List.length xs = 4 | NONE => false) | NONE => false)
             andalso (case Json.getField ("slicer", j2) of SOME v => (case Json.toArray v of SOME xs => List.length xs = 1 | NONE => false) | NONE => false)
             andalso (case Json.getField ("stats", j2) of
                        SOME sv => (case Json.getField ("calcPasses", sv) of SOME pv => Json.toInt pv = SOME 2 | NONE => false)
                      | NONE => false));

      Expect.raises ("CellSet.make rejects mismatched cell vector length",
        fn CellSet.CellBounds _ => true | _ => false,
        fn () => ignore (CellSet.make {
          cubeName = "Bad", slicer = [], axes = Vector.fromList [ax1],
          cells = Vector.fromList [], stats = zeroStats
        }));
      Expect.raises ("axisAt raises CellBounds on out-of-range axis",
        fn CellSet.CellBounds _ => true | _ => false,
        fn () => ignore (CellSet.axisAt (cs2, 2)));
      Expect.raises ("cellAt raises CellBounds on wrong arity",
        fn CellSet.CellBounds _ => true | _ => false,
        fn () => ignore (CellSet.cellAt (cs2, [0])));
      Expect.raises ("cellAt raises CellBounds on out-of-range coordinate",
        fn CellSet.CellBounds _ => true | _ => false,
        fn () => ignore (CellSet.cellAt (cs2, [0, 2])));
      Expect.raises ("cellByOrdinal raises CellBounds on negative ordinal",
        fn CellSet.CellBounds _ => true | _ => false,
        fn () => ignore (CellSet.cellByOrdinal (cs2, ~1)))
    end

  fun testAuditCoreRegressions () =
    let
      val tinyRat =
        CubeVal.VRational (Rational.make (IntInf.fromInt 1,
          IntInf.* (IntInf.fromInt 3, IntInf.pow (IntInf.fromInt 10, 40))))
      val hugePow2Rat =
        CubeVal.VRational (Rational.make (IntInf.fromInt 1,
          IntInf.pow (IntInf.fromInt 2, 2000)))
      val negZero = CubeVal.VReal (~0.0)

      (* CubeSchema: non-AggCount measure with empty sourceCol rejected; escaped calc member leaf resolved *)
      val badEmptySrc = CubeSchema.starCube {
        name = "BadSrc", factTable = "f", dims = [],
        measures = [CubeSchema.measure {name = "Sales", sourceCol = "", aggKind = CubeSchema.AggSum}]
      }
      val okCountEmptySrc = CubeSchema.starCube {
        name = "OkCnt", factTable = "f", dims = [],
        measures = [CubeSchema.measure {name = "Rows", sourceCol = "", aggKind = CubeSchema.AggCount}]
      }
      val escapedCalcCube : CubeSchema.cube_def = {
        name = "EscCalc", description = "",
        measureGroups = [{
          name = "MG", factTable = "f", dimUsages = [],
          measures = [CubeSchema.measure {name = "Rev", sourceCol = "rev", aggKind = CubeSchema.AggSum}],
          ignoreUnrelatedDims = false
        }],
        calcMembers = [{
          uniqueName = "[Measures].[Price [USD]]]",
          formulaMdx = "[Measures].[Rev] * 2",
          solveOrder = 1, formatString = NONE, visible = true
        }],
        namedSets = [], mdxScript = NONE,
        perspectives = [{
          name = "P1", measures = ["Price [USD]"], dimensions = [], namedSets = []
        }],
        defaultMeasure = SOME "Price [USD]",
        defaultDialect = CubeSchema.DialectSsas
      }

      (* CubeSchemaCodec: escaped ] in CalculatedMember name, plural VirtualCube wrappers, negative limits, nested ByAccount *)
      val xmlEsc =
        "<Schema name=\"EscCat\">\n"
        ^ "  <Cube name=\"C1\">\n"
        ^ "    <Table name=\"f1\"/>\n"
        ^ "    <Measure name=\"Rev\" column=\"rev\" aggregator=\"sum\"/>\n"
        ^ "    <CalculatedMember name=\"Price [USD]\" dimension=\"Measures\" formula=\"[Measures].[Rev] * 2\"/>\n"
        ^ "  </Cube>\n"
        ^ "  <VirtualCube name=\"V1\">\n"
        ^ "    <CubeUsages><CubeUsage cubeName=\"C1\"/></CubeUsages>\n"
        ^ "    <CalculatedMembers><CalculatedMember name=\"CalcV\" dimension=\"Measures\" formula=\"1\"/></CalculatedMembers>\n"
        ^ "    <NamedSets><NamedSet name=\"SetV\" formula=\"{[Measures].[Rev]}\"/></NamedSets>\n"
        ^ "  </VirtualCube>\n"
        ^ "</Schema>"
      val catEsc = CubeSchemaCodec.fromMondrianXml xmlEsc
      val c1Esc = List.nth (#cubes catEsc, 0)
      val v1Esc = List.nth (#cubes catEsc, 1)
      val cm1Uname = #uniqueName (hd (#calcMembers c1Esc))
      val catEscRound = CubeSchemaCodec.fromMondrianXml (CubeSchemaCodec.toMondrianXml catEsc)
      val cm1RoundUname = #uniqueName (hd (#calcMembers (List.nth (#cubes catEscRound, 0))))

      val negBytesLim : CubeVal.limits = {
        maxCells = #maxCells CubeVal.defaultLimits,
        maxAxisTuples = #maxAxisTuples CubeVal.defaultLimits,
        maxRecursionDepth = #maxRecursionDepth CubeVal.defaultLimits,
        maxSetSize = #maxSetSize CubeVal.defaultLimits,
        maxCuboidBytes = #maxCuboidBytes CubeVal.defaultLimits,
        maxWritebackLeaves = #maxWritebackLeaves CubeVal.defaultLimits,
        maxSchemaBytes = ~1,
        maxXmlDepth = 128
      }
      val nestedAcctCat : CubeSchema.catalog_def = {
        name = "BadNested",
        cubes = [CubeSchema.starCube {
          name = "C", factTable = "f", dims = [],
          measures = [{
            name = "M", sourceCol = "c",
            aggKind = CubeSchema.AggByAccount (fn _ => CubeSchema.AggByAccount (fn _ => CubeSchema.AggSum)),
            precision = CubeSchema.PrecReal, formatString = NONE, visible = true,
            timeDim = NONE, accountDim = NONE, nonEmptyBehavior = [], description = ""
          }]
        }]
      }

      (* CellSet: AxisNum with negative int uses ASCII '-' in toJson *)
      val zeroStats : CellSet.exec_stats = {
        molapHits = 0, rolapRelBatches = 0, rolapSqliteBatches = 0,
        sqliteRowsFetched = 0, calcPasses = 0, cellsEvaluated = 0,
        cellsNonEmpty = 0, pushedSqls = []
      }
      val csNegAxis = CellSet.make {
        cubeName = "NegAx", slicer = [],
        axes = Vector.fromList [{axisId = MdxAst.AxisNum ~1, hierarchies = [], positions = Vector.fromList []}],
        cells = Vector.fromList [], stats = zeroStats
      }
      val negAxJson = Json.encode (CellSet.toJson csNegAxis)
    in
      check ("CubeVal scientific format preserves tiny non-terminating and huge-denominator rationals",
             CubeVal.formatWithString "Scientific" tinyRat = "3.33E-41"
             andalso CubeVal.formatWithString "Scientific" hugePow2Rat = "8.71E-603"
             andalso CubeVal.formatWithString "0.00" hugePow2Rat = "0.00"
             andalso CubeVal.formatWithString "0.00" negZero = "0.00"
             andalso CubeVal.compare (CubeVal.divide (CubeVal.VReal 1.0, negZero), CubeVal.VError CubeVal.DivByZero) = EQUAL);

      check ("CubeSchema validates non-AggCount sourceCol and escaped bracket calc member names",
             not (List.null (CubeSchema.validate badEmptySrc))
             andalso CubeSchema.validate okCountEmptySrc = []
             andalso CubeSchema.validate escapedCalcCube = []);

      check ("CubeSchemaCodec escapes ] in CalculatedMember name and parses VirtualCube plural wrappers",
             cm1Uname = "[Measures].[Price [USD]]]"
             andalso cm1RoundUname = "[Measures].[Price [USD]]]"
             andalso List.length (#calcMembers v1Esc) = 1
             andalso List.length (#namedSets v1Esc) = 1);

      check ("CellSet.toJson uses ASCII minus on negative AxisNum",
             String.isSubstring "AXIS(-1)" negAxJson
             andalso not (String.isSubstring "AXIS(~1)" negAxJson));

      Expect.raises ("CubeSchemaCodec rejects empty factKeyCol attribute",
        fn CubeSchemaCodec.CodecError _ => true | _ => false,
        fn () => ignore (CubeSchemaCodec.fromMondrianXml
          "<Schema name=\"S\"><Cube name=\"C\"><Table name=\"f\"/><DimensionUsage name=\"D\" factKeyCol=\"\"/><Measure name=\"M\" column=\"m\" aggregator=\"sum\"/></Cube></Schema>"));
      Expect.raises ("CubeSchemaCodec XML rejects negative maxSchemaBytes",
        fn CubeSchemaCodec.CodecError _ => true | _ => false,
        fn () => ignore (CubeSchemaCodec.fromMondrianXmlWith negBytesLim "<Schema name=\"S\"/>"));
      Expect.raises ("CubeSchemaCodec JSON rejects negative maxSchemaBytes",
        fn CubeSchemaCodec.CodecError _ => true | _ => false,
        fn () => ignore (CubeSchemaCodec.fromJsonStringWith negBytesLim "{\"name\":\"S\",\"cubes\":[]}"));
      Expect.raises ("CubeSchemaCodec toMondrianXml rejects nested AggByAccount",
        fn CubeSchemaCodec.CodecError _ => true | _ => false,
        fn () => ignore (CubeSchemaCodec.toMondrianXml nestedAcctCat));
      Expect.raises ("CubeSchemaCodec toJson rejects nested AggByAccount",
        fn CubeSchemaCodec.CodecError _ => true | _ => false,
        fn () => ignore (CubeSchemaCodec.toJson nestedAcctCat))
    end

  val tests =
    Test.describe "cube/core"
      [Test.it "CubeVal-limits-predicates-conversions-compare" testCubeValBasics,
       Test.it "CubeVal-Empty-arithmetic-and-VError" testCubeValArithmetic,
       Test.it "CubeVal-FORMAT_STRING-presets-and-exact-rational" testFormatString,
       Test.it "CubeSchema-builders-validation-and-virtualCube" testCubeSchema,
       Test.it "CellSet-indexing-bounds-toRel-and-toJson" testCellSet,
       Test.it "Audit-core-schema-codec-regressions" testAuditCoreRegressions]
end

structure CubeCoreMain = Main (struct val name = "cube/core" val tests = CubeCoreTest.tests end)
val () = CubeCoreMain.main ()
