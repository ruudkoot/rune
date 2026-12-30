(* libraries: test/unit collections pretty calendar stats/core rational relation cube *)
(* Black-box unit tests for MdxParse, MdxAst round-trips and limits,
   CubeQuery parity with executeMdx, ~100 MDX functions, and DialectSsas vs
   DialectMondrian3 auto-exists semantics. *)
structure CubeMdxTest =
struct
  infix 1 |>
  fun x |> f = f x
  val check = Expect.that

  fun approx (a : real, b : real) : bool =
    Real.abs (a - b) <= 1.0E~6 * Real.max (1.0, Real.max (Real.abs a, Real.abs b))

  fun cellNumOpt (v : CubeVal.cell_val) : real option = CubeVal.toRealOpt v

  fun cellApprox (v : CubeVal.cell_val, expected : real) : bool =
    case cellNumOpt v of
      SOME r => approx (r, expected)
    | NONE => false

  fun ymd (y, m, d) = CivilDate.fromYmd {year = y, month = m, day = d}

  fun vecToList v = Vector.foldr (op ::) [] v

  (* Shared compact cube fixture with Time (Gregorian), Geo (Country->State->City),
     Product (ByCategory + ByBrand for AutoExists/LinkMember), and Sales/Units/Cost *)
  fun makeFixtureCube () : Cube.t * Cube.t =
    let
      val (timeDim, timeRel) = CubeDim.buildTimeDimension {
        dimName = "Date", hierName = "Calendar",
        system = CalendarSystem.Gregorian,
        grains = [CalendarSystem.GrainYear, CalendarSystem.GrainQuarter,
                  CalendarSystem.GrainMonth, CalendarSystem.GrainDay],
        range = DateRange.closed (ymd (2025, 1, 1), ymd (2026, 6, 30)),
        locale = NONE, hasAll = true
      }
      val _ = timeRel

      val cGeoId = RelCol.int "geo_id"
      val cCountry = RelCol.string "country"
      val cState = RelCol.string "state"
      val cCity = RelCol.string "city"
      val cPop = RelCol.int "pop"
      val geoTbl = Rel.fromColumns [
        RelCol.fromList cGeoId   [1,     2,     3,     4],
        RelCol.fromList cCountry ["USA", "USA", "USA", "Canada"],
        RelCol.fromList cState   ["NY",  "NY",  "CA",  "ON"],
        RelCol.fromList cCity    ["NYC", "BUF", "LA",  "TOR"],
        RelCol.fromList cPop     [800,   250,   390,   280]
      ]
      val hGeo = CubeDim.buildBalanced {
        dimName = "Geo", hierName = "Geo", hasAll = true, allCaption = "All",
        levels = [
          {name = "Country", keyCol = RelCol.any cCountry, nameCol = NONE, orderByCol = NONE,
           propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false},
          {name = "State", keyCol = RelCol.any cState, nameCol = NONE, orderByCol = NONE,
           propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false},
          {name = "City", keyCol = RelCol.any cGeoId, nameCol = SOME (RelCol.any cCity), orderByCol = NONE,
           propCols = [RelCol.any cPop], timeRole = CubeDim.TimeNone, hideEmpty = false}
        ],
        table = geoTbl
      }
      val geoDim = CubeDim.makeDimension {
        name = "Geo", keyCol = RelCol.any cGeoId,
        hierarchies = [hGeo], sourceTable = SOME geoTbl
      }

      val cProdId = RelCol.int "prod_id"
      val cCat = RelCol.string "cat"
      val cSub = RelCol.string "sub"
      val cBrand = RelCol.string "brand"
      val cPName = RelCol.string "pname"
      val prodTbl = Rel.fromColumns [
        RelCol.fromList cProdId [10, 11, 20, 21],
        RelCol.fromList cCat    ["Bikes", "Bikes", "Clothing", "Clothing"],
        RelCol.fromList cSub    ["Road", "Mountain", "Jerseys", "Gloves"],
        RelCol.fromList cBrand  ["Alpha", "Alpha", "Beta", "Beta"],
        RelCol.fromList cPName  ["Racer", "Trail", "ProTee", "Grip"]
      ]
      val hCat = CubeDim.buildBalanced {
        dimName = "Product", hierName = "ByCategory", hasAll = true, allCaption = "All",
        levels = [
          {name = "Category", keyCol = RelCol.any cCat, nameCol = NONE, orderByCol = NONE,
           propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false},
          {name = "Subcategory", keyCol = RelCol.any cSub, nameCol = NONE, orderByCol = NONE,
           propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false},
          {name = "Item", keyCol = RelCol.any cProdId, nameCol = SOME (RelCol.any cPName), orderByCol = NONE,
           propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}
        ],
        table = prodTbl
      }
      val hBrand = CubeDim.buildBalanced {
        dimName = "Product", hierName = "ByBrand", hasAll = true, allCaption = "All",
        levels = [
          {name = "Brand", keyCol = RelCol.any cBrand, nameCol = NONE, orderByCol = NONE,
           propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false},
          {name = "Item", keyCol = RelCol.any cProdId, nameCol = SOME (RelCol.any cPName), orderByCol = NONE,
           propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}
        ],
        table = prodTbl
      }
      val prodDim = CubeDim.makeDimension {
        name = "Product", keyCol = RelCol.any cProdId,
        hierarchies = [hCat, hBrand], sourceTable = SOME prodTbl
      }

      (* Facts spanning 2025 Q1..Q4 & 2026 Q1..Q2 *)
      val fDate = RelCol.date "date"
      val fGeo = RelCol.int "geo_id"
      val fProd = RelCol.int "prod_id"
      val fSales = RelCol.real "sales"
      val fCost = RelCol.real "cost"
      val fUnits = RelCol.int64 "units"

      val factRel = Rel.fromColumns [
        RelCol.fromList fDate [
          ymd (2025, 1, 15), ymd (2025, 2, 15), ymd (2025, 4, 15), ymd (2025, 10, 15),
          ymd (2026, 1, 10), ymd (2026, 1, 20), ymd (2026, 2, 10), ymd (2026, 4, 10)
        ],
        RelCol.fromList fGeo  [1,    2,    3,    4,    1,    2,    3,    4],
        RelCol.fromList fProd [10,   11,   20,   21,   10,   11,   20,   21],
        RelCol.fromList fSales[100.0, 200.0, 300.0, 400.0, 150.0, 250.0, 350.0, 450.0],
        RelCol.fromList fCost [ 60.0, 120.0, 150.0, 200.0,  90.0, 150.0, 175.0, 225.0],
        RelCol.fromList fUnits[
          Int64.fromInt 1, Int64.fromInt 2, Int64.fromInt 3, Int64.fromInt 4,
          Int64.fromInt 2, Int64.fromInt 3, Int64.fromInt 4, Int64.fromInt 5
        ]
      ]

      val schema = CubeSchema.starCube {
        name = "Sales",
        factTable = "fact_sales",
        dims = [
          CubeSchema.dimUsage {roleName = "Date", dimName = "Date", factKeyCol = "date", dimKeyCol = "date"},
          CubeSchema.dimUsage {roleName = "Geo", dimName = "Geo", factKeyCol = "geo_id", dimKeyCol = "geo_id"},
          CubeSchema.dimUsage {roleName = "Product", dimName = "Product", factKeyCol = "prod_id", dimKeyCol = "prod_id"}
        ],
        measures = [
          CubeSchema.measure {name = "Sales", sourceCol = "sales", aggKind = CubeSchema.AggSum},
          CubeSchema.measure {name = "Cost", sourceCol = "cost", aggKind = CubeSchema.AggSum},
          {name = "Units", sourceCol = "units", aggKind = CubeSchema.AggSum,
           precision = CubeSchema.PrecInt64, formatString = NONE, visible = true,
           timeDim = NONE, accountDim = NONE, nonEmptyBehavior = [], description = ""}
        ]
      }

      val cBase = Cube.build {
        schema = schema,
        dimensions = [timeDim, geoDim, prodDim],
        facts = [("Sales", Cube.FactRel factRel)]
      }

      (* Also an IsoWeek cube for WTD coverage *)
      val (isoDim, _) = CubeDim.buildTimeDimension {
        dimName = "IsoDate", hierName = "IsoWeek",
        system = CalendarSystem.IsoWeek,
        grains = [CalendarSystem.GrainYear, CalendarSystem.GrainWeek, CalendarSystem.GrainDay],
        range = DateRange.closed (ymd (2026, 1, 5), ymd (2026, 1, 18)),
        locale = NONE, hasAll = true
      }
      val isoFact = Rel.fromColumns [
        RelCol.fromList fDate [ymd (2026, 1, 5), ymd (2026, 1, 6), ymd (2026, 1, 12)],
        RelCol.fromList fSales [10.0, 20.0, 50.0]
      ]
      val isoSchema = CubeSchema.starCube {
        name = "Weekly",
        factTable = "fact_w",
        dims = [CubeSchema.dimUsage {roleName = "IsoDate", dimName = "IsoDate", factKeyCol = "date", dimKeyCol = "date"}],
        measures = [CubeSchema.measure {name = "Sales", sourceCol = "sales", aggKind = CubeSchema.AggSum}]
      }
      val cIso = Cube.build {schema = isoSchema, dimensions = [isoDim], facts = [("Weekly", Cube.FactRel isoFact)]}
    in
      (cBase, cIso)
    end

  fun testParseAstRoundTripAndLimits () =
    let
      val qText =
        "/* leading comment */\n"
        ^ "WITH\n"
        ^ "  MEMBER [Measures].[Margin] AS [Measures].[Sales] - [Measures].[Cost], SOLVE_ORDER = 2, FORMAT_STRING = \"Currency\"\n"
        ^ "  SET [TopCities] AS { [Geo].[Geo].[USA].[NY].[NYC], [Geo].[Geo].&[2] }\n"
        ^ "  CELL CALCULATION [FixZero] FOR ([Measures].[Sales]) AS [Measures].[Sales] * 2, CONDITION = [Measures].[Sales] > 0\n"
        ^ "SELECT -- line comment\n"
        ^ "  NON EMPTY {[Measures].[Sales], [Measures].[Margin]} ON COLUMNS,\n"
        ^ "  NON EMPTY [TopCities] HAVING [Measures].[Sales] > 100 ON ROWS\n"
        ^ "FROM (SELECT {[Geo].[Geo].[USA]} ON COLUMNS FROM [Sales]) // subselect\n"
        ^ "WHERE ([Date].[Calendar].[2026])\n"
        ^ "CELL PROPERTIES VALUE, FORMATTED_VALUE"

      val q1 = MdxParse.parseSelect qText
      val s1 = MdxAst.queryToString q1
      val q2 = MdxParse.parseSelect s1
      val s2 = MdxAst.queryToString q2

      val dtText = "DRILLTHROUGH MAXROWS 5 FIRSTROWSET 1 SELECT {[Measures].[Sales]} ON COLUMNS FROM [Sales] RETURN [Geo].[Geo].[City]"
      val dtStmt = MdxParse.parse dtText
      val dtStr = MdxAst.stmtToString dtStmt
      val dtStr2 = MdxAst.stmtToString (MdxParse.parse dtStr)

      val ucText = "UPDATE CUBE [Sales] SET ([Measures].[Sales], [Geo].[Geo].[USA]) = 500 USE_WEIGHTED_ALLOCATION BY [Measures].[Cost]"
      val ucStmt = MdxParse.parse ucText
      val ucStr = MdxAst.stmtToString ucStmt
      val ucStr2 = MdxAst.stmtToString (MdxParse.parse ucStr)

      (* Precedence: 1 + 2 * 3 ^ 2 = 19, NOT false AND true = true, 2 ^ 3 ^ 2 *)
      val ePrec = MdxParse.parseExpr "1 + 2 * 3 ^ 2"
      val munComp = MdxParse.parseMun "[Date].[Calendar].&[2026]&[1]"

      val limBytes : CubeVal.limits = {
        maxCells = #maxCells CubeVal.defaultLimits,
        maxAxisTuples = #maxAxisTuples CubeVal.defaultLimits,
        maxRecursionDepth = #maxRecursionDepth CubeVal.defaultLimits,
        maxSetSize = #maxSetSize CubeVal.defaultLimits,
        maxCuboidBytes = #maxCuboidBytes CubeVal.defaultLimits,
        maxWritebackLeaves = #maxWritebackLeaves CubeVal.defaultLimits,
        maxSchemaBytes = 20,
        maxXmlDepth = #maxXmlDepth CubeVal.defaultLimits
      }
      val limDepth : CubeVal.limits = {
        maxCells = #maxCells CubeVal.defaultLimits,
        maxAxisTuples = #maxAxisTuples CubeVal.defaultLimits,
        maxRecursionDepth = #maxRecursionDepth CubeVal.defaultLimits,
        maxSetSize = #maxSetSize CubeVal.defaultLimits,
        maxCuboidBytes = #maxCuboidBytes CubeVal.defaultLimits,
        maxWritebackLeaves = #maxWritebackLeaves CubeVal.defaultLimits,
        maxSchemaBytes = #maxSchemaBytes CubeVal.defaultLimits,
        maxXmlDepth = 3
      }
      val deepMdx = "SELECT {((((([Measures].[Sales])))))} ON COLUMNS FROM [Sales]"
    in
      check ("MdxParse + MdxAst canonical round-trip for SELECT, DRILLTHROUGH, UPDATE CUBE",
             s1 = s2
             andalso dtStr = dtStr2
             andalso ucStr = ucStr2
             andalso String.size (Pretty.render 80 (MdxAst.stmtToDoc (MdxAst.SelectStmt q1))) > 0);

      check ("composite &[k1]&[k2] MUN and precedence AST shape",
             (case munComp of
                [MdxAst.SegName "Date", MdxAst.SegName "Calendar", MdxAst.SegKey ["2026", "1"]] => true
              | _ => false)
             andalso (case ePrec of
                        MdxAst.BinOp (MdxAst.BinAdd, MdxAst.LitVal _,
                          MdxAst.BinOp (MdxAst.BinMul, MdxAst.LitVal _,
                            MdxAst.BinOp (MdxAst.BinPow, _, _))) => true
                      | _ => false));

      Expect.raises ("maxSchemaBytes raises MdxParse.SyntaxError",
        fn MdxParse.SyntaxError _ => true | _ => false,
        fn () => ignore (MdxParse.parseWith limBytes "SELECT {[Measures].[Sales]} ON COLUMNS FROM [Sales]"));
      Expect.raises ("maxXmlDepth raises MdxParse.SyntaxError on deep parens",
        fn MdxParse.SyntaxError _ => true | _ => false,
        fn () => ignore (MdxParse.parseWith limDepth deepMdx))
    end

  fun testCubeQueryParity () =
    let
      val (c, _) = makeFixtureCube ()
      val q =
        CubeQuery.fromCube "Sales"
        |> (fn q0 =>
              CubeQuery.withMember {
                mun = ["Measures", "Margin"],
                expr = CubeQuery.sub (CubeQuery.cellOf (CubeQuery.measure "Sales"),
                                      CubeQuery.cellOf (CubeQuery.measure "Cost")),
                solveOrder = SOME 1,
                formatString = SOME "0.00"
              } q0)
        |> (fn q0 =>
              CubeQuery.onColumns (true,
                CubeQuery.setOf [CubeQuery.measure "Sales", CubeQuery.measure "Margin"]) q0)
        |> (fn q0 =>
              CubeQuery.onRows (true,
                CubeQuery.order (
                  CubeQuery.filter (
                    CubeQuery.descendants (CubeQuery.member ["Geo", "Geo", "All"], SOME ["Geo", "Geo", "City"], CubeQuery.Self),
                    CubeQuery.gt (CubeQuery.cellOf (CubeQuery.measure "Sales"), CubeQuery.litReal 100.0)),
                  CubeQuery.cellOf (CubeQuery.measure "Sales"),
                  CubeQuery.BDesc)) q0)
        |> (fn q0 => CubeQuery.whereSlicer (CubeQuery.member ["Date", "Calendar", "2026"]) q0)

      val csDsl = Cube.query c q
      val mdxStr = CubeQuery.toMdxString q
      val csMdx = Cube.executeMdx c mdxStr
      val nr = Vector.length (#positions (CellSet.axisAt (csDsl, 1)))
      val nc = Vector.length (#positions (CellSet.axisAt (csDsl, 0)))
    in
      check ("CubeQuery typed DSL parity with executeMdx",
             nr = 4 andalso nc = 2
             andalso nr = Vector.length (#positions (CellSet.axisAt (csMdx, 1)))
             andalso List.all (fn r =>
               CubeVal.equal (CellSet.valueAt (csDsl, [0, r]), CellSet.valueAt (csMdx, [0, r]))
               andalso CubeVal.equal (CellSet.valueAt (csDsl, [1, r]), CellSet.valueAt (csMdx, [1, r])))
               [0, 1, 2, 3]
             andalso cellApprox (CellSet.valueAt (csDsl, [0, 0]), 450.0)
             andalso cellApprox (CellSet.valueAt (csDsl, [1, 0]), 225.0))
    end

  fun evalScalarMdx (c : Cube.t, withClause : string, exprMdx : string, whereClause : string) : CubeVal.cell_val =
    let
      val mdx =
        "WITH " ^ withClause ^ (if withClause = "" then "" else " ")
        ^ "MEMBER [Measures].[__Probe] AS " ^ exprMdx ^ " "
        ^ "SELECT {[Measures].[__Probe]} ON COLUMNS FROM [" ^ Cube.name c ^ "]"
        ^ (if whereClause = "" then "" else " WHERE " ^ whereClause)
      val cs = Cube.executeMdx c mdx
    in
      CellSet.valueAt (cs, [0])
    end

  fun testSetAndHierarchyFunctions () =
    let
      val (c, _) = makeFixtureCube ()
      val cSet1 =
        "SELECT "
        ^ "  CrossJoin({[Geo].[Geo].[USA]}, {[Measures].[Sales], [Measures].[Cost]}) ON COLUMNS, "
        ^ "  NonEmpty([Geo].[Geo].[City].Members, {[Measures].[Sales]}) ON ROWS "
        ^ "FROM [Sales]"
      val cs1 = Cube.executeMdx c cSet1

      (* Test a broad batch of set & hierarchy functions via WITH MEMBER / Count / SetToStr *)
      val qSetFns =
        "WITH "
        ^ "MEMBER [Measures].[CntCJ] AS Count([Geo].[Geo].[Country].Members * {[Product].[ByCategory].[Bikes], [Product].[ByCategory].[Clothing]}) "
        ^ "MEMBER [Measures].[CntNE] AS Count(NonEmpty([Geo].[Geo].[City].Members, {[Measures].[Sales]})) "
        ^ "MEMBER [Measures].[CntNECJ] AS Count(NonEmptyCrossJoin([Geo].[Geo].[Country].Members, [Product].[ByCategory].[Category].Members)) "
        ^ "MEMBER [Measures].[CntFilt] AS Count(Filter([Geo].[Geo].[City].Members, [Measures].[Sales] >= 400)) "
        ^ "MEMBER [Measures].[SumTop2] AS Sum(TopCount([Geo].[Geo].[City].Members, 2, [Measures].[Sales]), [Measures].[Sales]) "
        ^ "MEMBER [Measures].[SumBot2] AS Sum(BottomCount([Geo].[Geo].[City].Members, 2, [Measures].[Sales]), [Measures].[Sales]) "
        ^ "MEMBER [Measures].[CntTopPct] AS Count(TopPercent([Geo].[Geo].[City].Members, 50, [Measures].[Sales])) "
        ^ "MEMBER [Measures].[CntBotPct] AS Count(BottomPercent([Geo].[Geo].[City].Members, 30, [Measures].[Sales])) "
        ^ "MEMBER [Measures].[CntTopSum] AS Count(TopSum([Geo].[Geo].[City].Members, 1000, [Measures].[Sales])) "
        ^ "MEMBER [Measures].[CntBotSum] AS Count(BottomSum([Geo].[Geo].[City].Members, 500, [Measures].[Sales])) "
        ^ "MEMBER [Measures].[CntUnion] AS Count(Union({[Geo].[Geo].[USA]}, {[Geo].[Geo].[USA], [Geo].[Geo].[Canada]})) "
        ^ "MEMBER [Measures].[CntUnionAll] AS Count(Union({[Geo].[Geo].[USA]}, {[Geo].[Geo].[USA]}, ALL)) "
        ^ "MEMBER [Measures].[CntInter] AS Count(Intersect({[Geo].[Geo].[USA], [Geo].[Geo].[Canada]}, {[Geo].[Geo].[Canada]})) "
        ^ "MEMBER [Measures].[CntExc] AS Count(Except({[Geo].[Geo].[USA], [Geo].[Geo].[Canada]}, {[Geo].[Geo].[Canada]})) "
        ^ "MEMBER [Measures].[CntDist] AS Count(Distinct({[Geo].[Geo].[USA], [Geo].[Geo].[USA], [Geo].[Geo].[Canada]})) "
        ^ "MEMBER [Measures].[CntGen] AS Count(Generate({[Geo].[Geo].[USA], [Geo].[Geo].[Canada]}, [Geo].[Geo].CurrentMember.Children)) "
        ^ "MEMBER [Measures].[CntExt] AS Count(Extract([Geo].[Geo].[Country].Members * [Product].[ByCategory].[Category].Members, [Geo].[Geo])) "
        ^ "MEMBER [Measures].[CntExists] AS Count(Exists([Geo].[Geo].[City].Members, {[Geo].[Geo].[USA].[NY]})) "
        ^ "MEMBER [Measures].[CntHead] AS Count(Head([Geo].[Geo].[City].Members, 2)) "
        ^ "MEMBER [Measures].[CntTail] AS Count(Tail([Geo].[Geo].[City].Members, 2)) "
        ^ "MEMBER [Measures].[CntSub] AS Count(Subset([Geo].[Geo].[City].Members, 1, 2)) "
        ^ "MEMBER [Measures].[CntHier] AS Count(Hierarchize({[Geo].[Geo].[USA].[NY].[NYC], [Geo].[Geo].[USA]}, POST)) "
        ^ "MEMBER [Measures].[CntOrder] AS Count(Order([Geo].[Geo].[City].Members, [Measures].[Sales], BDESC)) "
        ^ "MEMBER [Measures].[TestCalc] AS 1 "
        ^ "MEMBER [Measures].[CntStrip] AS Count(StripCalculatedMembers([Measures].AllMembers)) "
        ^ "MEMBER [Measures].[CntAddCalc] AS Count(AddCalculatedMembers([Measures].Members)) "
        ^ "MEMBER [Measures].[CntDDLvl] AS Count(DrilldownLevel({[Geo].[Geo].[USA]})) "
        ^ "MEMBER [Measures].[CntDDMem] AS Count(DrilldownMember({[Geo].[Geo].[USA]}, {[Geo].[Geo].[USA]})) "
        ^ "MEMBER [Measures].[CntDULvl] AS Count(DrillupLevel({[Geo].[Geo].[USA], [Geo].[Geo].[USA].[NY]})) "
        ^ "MEMBER [Measures].[CntDUMem] AS Count(DrillupMember({[Geo].[Geo].[USA], [Geo].[Geo].[USA].[NY]}, {[Geo].[Geo].[USA]})) "
        ^ "MEMBER [Measures].[CntTog] AS Count(ToggleDrillState({[Geo].[Geo].[USA], [Geo].[Geo].[USA].[NY]}, {[Geo].[Geo].[USA]})) "
        ^ "SELECT { "
        ^ "  [Measures].[CntCJ], [Measures].[CntNE], [Measures].[CntNECJ], [Measures].[CntFilt], "
        ^ "  [Measures].[SumTop2], [Measures].[SumBot2], [Measures].[CntTopPct], [Measures].[CntBotPct], "
        ^ "  [Measures].[CntTopSum], [Measures].[CntBotSum], [Measures].[CntUnion], [Measures].[CntUnionAll], "
        ^ "  [Measures].[CntInter], [Measures].[CntExc], [Measures].[CntDist], [Measures].[CntGen], "
        ^ "  [Measures].[CntExt], [Measures].[CntExists], [Measures].[CntHead], [Measures].[CntTail], "
        ^ "  [Measures].[CntSub], [Measures].[CntHier], [Measures].[CntOrder], [Measures].[CntStrip], "
        ^ "  [Measures].[CntAddCalc], [Measures].[CntDDLvl], [Measures].[CntDDMem], [Measures].[CntDULvl], "
        ^ "  [Measures].[CntDUMem], [Measures].[CntTog] "
        ^ "} ON COLUMNS FROM [Sales]"
      val csSet = Cube.executeMdx c qSetFns

      (* Hierarchy & member navigation + Descendants all 8 flags *)
      val qNavFns =
        "WITH "
        ^ "MEMBER [Measures].[N_AllMems] AS Count([Geo].[Geo].AllMembers) "
        ^ "MEMBER [Measures].[N_Ch] AS Count([Geo].[Geo].[USA].Children) "
        ^ "MEMBER [Measures].[N_Par] AS [Geo].[Geo].[USA].[NY].[NYC].Parent.Name "
        ^ "MEMBER [Measures].[N_FirstCh] AS [Geo].[Geo].[USA].FirstChild.Name "
        ^ "MEMBER [Measures].[N_LastCh] AS [Geo].[Geo].[USA].LastChild.Name "
        ^ "MEMBER [Measures].[N_FirstSib] AS [Geo].[Geo].[USA].[NY].[NYC].FirstSibling.Name "
        ^ "MEMBER [Measures].[N_LastSib] AS [Geo].[Geo].[USA].[NY].[BUF].LastSibling.Name "
        ^ "MEMBER [Measures].[N_Sibs] AS Count([Geo].[Geo].[USA].[NY].Siblings) "
        ^ "MEMBER [Measures].[N_Next] AS [Geo].[Geo].[USA].[NY].[NYC].NextMember.Name "
        ^ "MEMBER [Measures].[N_Prev] AS [Geo].[Geo].[USA].[NY].[BUF].PrevMember.Name "
        ^ "MEMBER [Measures].[N_Lag] AS [Geo].[Geo].[USA].[NY].[BUF].Lag(1).Name "
        ^ "MEMBER [Measures].[N_Lead] AS [Geo].[Geo].[USA].[NY].[NYC].Lead(1).Name "
        ^ "MEMBER [Measures].[N_Lvl] AS [Geo].[Geo].[USA].[NY].Level.Name "
        ^ "MEMBER [Measures].[N_Hier] AS [Geo].[Geo].[USA].Hierarchy.Name "
        ^ "MEMBER [Measures].[N_Dim] AS [Geo].[Geo].[USA].Dimension.Name "
        ^ "MEMBER [Measures].[N_Anc] AS Ancestor([Geo].[Geo].[USA].[NY].[NYC], [Geo].[Geo].[Country]).Name "
        ^ "MEMBER [Measures].[N_Ancs] AS Count(Ancestors([Geo].[Geo].[USA].[NY].[NYC], 2)) "
        ^ "MEMBER [Measures].[N_Asc] AS Count(Ascendants([Geo].[Geo].[USA].[NY].[NYC])) "
        ^ "MEMBER [Measures].[N_D_Self] AS Count(Descendants([Geo].[Geo].[USA], [Geo].[Geo].[State], SELF)) "
        ^ "MEMBER [Measures].[N_D_After] AS Count(Descendants([Geo].[Geo].[USA], [Geo].[Geo].[State], AFTER)) "
        ^ "MEMBER [Measures].[N_D_Before] AS Count(Descendants([Geo].[Geo].[USA], [Geo].[Geo].[State], BEFORE)) "
        ^ "MEMBER [Measures].[N_D_BefAft] AS Count(Descendants([Geo].[Geo].[USA], [Geo].[Geo].[State], BEFORE_AND_AFTER)) "
        ^ "MEMBER [Measures].[N_D_SelfAft] AS Count(Descendants([Geo].[Geo].[USA], [Geo].[Geo].[State], SELF_AND_AFTER)) "
        ^ "MEMBER [Measures].[N_D_SelfBef] AS Count(Descendants([Geo].[Geo].[USA], [Geo].[Geo].[State], SELF_AND_BEFORE)) "
        ^ "MEMBER [Measures].[N_D_All] AS Count(Descendants([Geo].[Geo].[USA], [Geo].[Geo].[State], SELF_BEFORE_AFTER)) "
        ^ "MEMBER [Measures].[N_D_Leaves] AS Count(Descendants([Geo].[Geo].[USA], , LEAVES)) "
        ^ "MEMBER [Measures].[N_Cousin] AS Cousin([Geo].[Geo].[USA].[CA].[LA], [Geo].[Geo].[USA].[NY]).Name "
        ^ "MEMBER [Measures].[N_Link] AS LinkMember([Product].[ByCategory].[Bikes].[Road].[Racer], [Product].[ByBrand]).Name "
        ^ "MEMBER [Measures].[N_MemsFn] AS Count(Members(\"[Geo].[Geo].[Country]\")) "
        ^ "MEMBER [Measures].[N_LeavesFn] AS Count(Leaves([Geo].[Geo].[USA])) "
        ^ "SELECT { "
        ^ "  [Measures].[N_AllMems], [Measures].[N_Ch], [Measures].[N_Par], [Measures].[N_FirstCh], "
        ^ "  [Measures].[N_LastCh], [Measures].[N_FirstSib], [Measures].[N_LastSib], [Measures].[N_Sibs], "
        ^ "  [Measures].[N_Next], [Measures].[N_Prev], [Measures].[N_Lag], [Measures].[N_Lead], "
        ^ "  [Measures].[N_Lvl], [Measures].[N_Hier], [Measures].[N_Dim], [Measures].[N_Anc], "
        ^ "  [Measures].[N_Ancs], [Measures].[N_Asc], [Measures].[N_D_Self], [Measures].[N_D_After], "
        ^ "  [Measures].[N_D_Before], [Measures].[N_D_BefAft], [Measures].[N_D_SelfAft], [Measures].[N_D_SelfBef], "
        ^ "  [Measures].[N_D_All], [Measures].[N_D_Leaves], [Measures].[N_Cousin], [Measures].[N_Link], "
        ^ "  [Measures].[N_MemsFn], [Measures].[N_LeavesFn] "
        ^ "} ON COLUMNS FROM [Sales]"
      val csNav = Cube.executeMdx c qNavFns
    in
      check ("CrossJoin & NonEmpty axes",
             Vector.length (#positions (CellSet.axisAt (cs1, 0))) = 2
             andalso Vector.length (#positions (CellSet.axisAt (cs1, 1))) = 4);

      check ("set algebra, Top*/Bottom*, Drilldown/Drillup, Strip/AddCalculatedMembers",
             cellApprox (CellSet.valueAt (csSet, [0]), 4.0)   (* CntCJ: 2 countries * 2 cats *)
             andalso cellApprox (CellSet.valueAt (csSet, [1]), 4.0)  (* CntNE: 4 cities *)
             andalso cellApprox (CellSet.valueAt (csSet, [2]), 4.0)  (* CntNECJ *)
             andalso cellApprox (CellSet.valueAt (csSet, [3]), 3.0)  (* CntFilt >= 400: LA=650, TOR=850, BUF=450 *)
             andalso cellApprox (CellSet.valueAt (csSet, [4]), 1500.0)(* SumTop2: TOR(850)+LA(650) *)
             andalso cellApprox (CellSet.valueAt (csSet, [5]), 700.0) (* SumBot2: NYC(250)+BUF(450) *)
             andalso cellApprox (CellSet.valueAt (csSet, [6]), 2.0)   (* CntTopPct *)
             andalso cellApprox (CellSet.valueAt (csSet, [7]), 2.0)   (* CntBotPct *)
             andalso cellApprox (CellSet.valueAt (csSet, [8]), 2.0)   (* CntTopSum *)
             andalso cellApprox (CellSet.valueAt (csSet, [9]), 2.0)   (* CntBotSum *)
             andalso cellApprox (CellSet.valueAt (csSet, [10]), 2.0)  (* Union *)
             andalso cellApprox (CellSet.valueAt (csSet, [11]), 2.0)  (* Union ALL *)
             andalso cellApprox (CellSet.valueAt (csSet, [12]), 1.0)  (* Intersect *)
             andalso cellApprox (CellSet.valueAt (csSet, [13]), 1.0)  (* Except *)
             andalso cellApprox (CellSet.valueAt (csSet, [14]), 2.0)  (* Distinct *)
             andalso cellApprox (CellSet.valueAt (csSet, [15]), 3.0)  (* Generate: CA, NY, ON *)
             andalso cellApprox (CellSet.valueAt (csSet, [16]), 2.0)  (* Extract *)
             andalso cellApprox (CellSet.valueAt (csSet, [17]), 2.0)  (* Exists: BUF, NYC *)
             andalso cellApprox (CellSet.valueAt (csSet, [18]), 2.0)  (* Head *)
             andalso cellApprox (CellSet.valueAt (csSet, [19]), 2.0)  (* Tail *)
             andalso cellApprox (CellSet.valueAt (csSet, [20]), 2.0)  (* Subset *)
             andalso cellApprox (CellSet.valueAt (csSet, [21]), 2.0)  (* Hierarchize POST *)
             andalso cellApprox (CellSet.valueAt (csSet, [22]), 4.0)  (* Order BDESC *)
             andalso cellApprox (CellSet.valueAt (csSet, [23]), 3.0)  (* StripCalculatedMembers: Sales, Cost, Units *)
             andalso cellApprox (CellSet.valueAt (csSet, [24]), 34.0) (* AddCalculatedMembers: 3 base + 31 WITH MEMBERs *)
             andalso cellApprox (CellSet.valueAt (csSet, [25]), 3.0)  (* DrilldownLevel: USA + CA, NY *)
             andalso cellApprox (CellSet.valueAt (csSet, [26]), 3.0)  (* DrilldownMember *)
             andalso cellApprox (CellSet.valueAt (csSet, [27]), 1.0)  (* DrillupLevel *)
             andalso cellApprox (CellSet.valueAt (csSet, [28]), 1.0)  (* DrillupMember *)
             andalso cellApprox (CellSet.valueAt (csSet, [29]), 1.0)); (* ToggleDrillState *)

      check ("hierarchy navigation, Descendants (all 8 flags), Cousin, LinkMember, Leaves",
             cellApprox (CellSet.valueAt (csNav, [0]), 10.0) (* AllMembers *)
             andalso cellApprox (CellSet.valueAt (csNav, [1]), 2.0)  (* USA.Children: CA, NY *)
             andalso CubeVal.toString (CellSet.valueAt (csNav, [2])) = "NY"
             andalso (CubeVal.toString (CellSet.valueAt (csNav, [3])) = "CA" orelse CubeVal.toString (CellSet.valueAt (csNav, [3])) = "NY")
             andalso (CubeVal.toString (CellSet.valueAt (csNav, [4])) = "NY" orelse CubeVal.toString (CellSet.valueAt (csNav, [4])) = "CA")
             andalso CubeVal.toString (CellSet.valueAt (csNav, [5])) = "NYC"
             andalso CubeVal.toString (CellSet.valueAt (csNav, [6])) = "BUF"
             andalso cellApprox (CellSet.valueAt (csNav, [7]), 2.0)  (* NY.Siblings *)
             andalso CubeVal.toString (CellSet.valueAt (csNav, [8])) = "BUF"
             andalso CubeVal.toString (CellSet.valueAt (csNav, [9])) = "NYC"
             andalso CubeVal.toString (CellSet.valueAt (csNav, [10])) = "NYC"
             andalso CubeVal.toString (CellSet.valueAt (csNav, [11])) = "BUF"
             andalso CubeVal.toString (CellSet.valueAt (csNav, [12])) = "State"
             andalso CubeVal.toString (CellSet.valueAt (csNav, [13])) = "Geo"
             andalso CubeVal.toString (CellSet.valueAt (csNav, [14])) = "Geo"
             andalso CubeVal.toString (CellSet.valueAt (csNav, [15])) = "USA"
             andalso cellApprox (CellSet.valueAt (csNav, [16]), 1.0)
             andalso cellApprox (CellSet.valueAt (csNav, [17]), 4.0) (* Ascendants: NYC, NY, USA, All *)
             andalso cellApprox (CellSet.valueAt (csNav, [18]), 2.0) (* SELF: CA, NY *)
             andalso cellApprox (CellSet.valueAt (csNav, [19]), 3.0) (* AFTER: LA, NYC, BUF *)
             andalso cellApprox (CellSet.valueAt (csNav, [20]), 1.0) (* BEFORE: USA *)
             andalso cellApprox (CellSet.valueAt (csNav, [21]), 4.0) (* BEFORE_AND_AFTER *)
             andalso cellApprox (CellSet.valueAt (csNav, [22]), 5.0) (* SELF_AND_AFTER *)
             andalso cellApprox (CellSet.valueAt (csNav, [23]), 3.0) (* SELF_AND_BEFORE *)
             andalso cellApprox (CellSet.valueAt (csNav, [24]), 6.0) (* SELF_BEFORE_AFTER *)
             andalso cellApprox (CellSet.valueAt (csNav, [25]), 3.0) (* LEAVES *)
             andalso CubeVal.toString (CellSet.valueAt (csNav, [26])) = "NYC" (* Cousin *)
             andalso CubeVal.toString (CellSet.valueAt (csNav, [27])) = "Racer" (* LinkMember *)
             andalso cellApprox (CellSet.valueAt (csNav, [28]), 2.0) (* Members("...") *)
             andalso cellApprox (CellSet.valueAt (csNav, [29]), 3.0)) (* Leaves(USA) *)
    end

  fun testTimeStatsAndScalarFunctions () =
    let
      val (c, cIso) = makeFixtureCube ()

      (* Time intelligence on 2026-02-10: 2026-Q1 has Jan (150+250=400) + Feb (350) = 750 *)
      val qTime =
        "WITH "
        ^ "MEMBER [Measures].[T_YTD] AS Sum(YTD([Date].[Calendar].[2026-02]), [Measures].[Sales]) "
        ^ "MEMBER [Measures].[T_QTD] AS Sum(QTD([Date].[Calendar].[2026-02]), [Measures].[Sales]) "
        ^ "MEMBER [Measures].[T_MTD] AS Sum(MTD([Date].[Calendar].[2026-02-10]), [Measures].[Sales]) "
        ^ "MEMBER [Measures].[T_PTD] AS Sum(PeriodsToDate([Date].[Calendar].[Year], [Date].[Calendar].[2026-02]), [Measures].[Sales]) "
        ^ "MEMBER [Measures].[T_Par] AS (ParallelPeriod([Date].[Calendar].[Year], 1, [Date].[Calendar].[2026-02]), [Measures].[Sales]) "
        ^ "MEMBER [Measures].[T_Open] AS OpeningPeriod([Date].[Calendar].[Month], [Date].[Calendar].[2026].[2026-Q1]).Name "
        ^ "MEMBER [Measures].[T_Close] AS ClosingPeriod([Date].[Calendar].[Month], [Date].[Calendar].[2026].[2026-Q1]).Name "
        ^ "MEMBER [Measures].[T_Last2] AS Sum(LastPeriods(2, [Date].[Calendar].[2026-02]), [Measures].[Sales]) "
        ^ "MEMBER [Measures].[T_Betw] AS Sum(PeriodsBetween([Date].[Calendar].[2026-01], [Date].[Calendar].[2026-02]), [Measures].[Sales]) "
        ^ "SELECT { "
        ^ "  [Measures].[T_YTD], [Measures].[T_QTD], [Measures].[T_MTD], [Measures].[T_PTD], "
        ^ "  [Measures].[T_Par], [Measures].[T_Open], [Measures].[T_Close], [Measures].[T_Last2], "
        ^ "  [Measures].[T_Betw] "
        ^ "} ON COLUMNS FROM [Sales]"
      val csTime = Cube.executeMdx c qTime

      (* WTD on IsoWeek cube *)
      val wtdV = evalScalarMdx (cIso, "", "Sum(WTD([IsoDate].[IsoWeek].[2026-01-06]), [Measures].[Sales])", "")

      (* Statistical & Regression functions over 4 cities: Sales = {NYC:250, BUF:450, LA:650, TOR:850}, Cost = {150, 270, 325, 425} *)
      val qStats =
        "WITH "
        ^ "SET [Cities] AS [Geo].[Geo].[City].Members "
        ^ "MEMBER [Measures].[S_Agg] AS Aggregate(CrossJoin([Cities], {[Measures].[Sales]})) "
        ^ "MEMBER [Measures].[S_Sum] AS Sum([Cities], [Measures].[Sales]) "
        ^ "MEMBER [Measures].[S_Avg] AS Avg([Cities], [Measures].[Sales]) "
        ^ "MEMBER [Measures].[S_Min] AS Min([Cities], [Measures].[Sales]) "
        ^ "MEMBER [Measures].[S_Max] AS Max([Cities], [Measures].[Sales]) "
        ^ "MEMBER [Measures].[S_CntInc] AS Count([Cities], INCLUDEEMPTY) "
        ^ "MEMBER [Measures].[S_CntExc] AS Count([Cities], EXCLUDEEMPTY) "
        ^ "MEMBER [Measures].[S_DistCnt] AS DistinctCount([Cities], [Measures].[Sales]) "
        ^ "MEMBER [Measures].[S_Med] AS Median([Cities], [Measures].[Sales]) "
        ^ "MEMBER [Measures].[S_Stdev] AS Stddev([Cities], [Measures].[Sales]) "
        ^ "MEMBER [Measures].[S_StdevP] AS StddevP([Cities], [Measures].[Sales]) "
        ^ "MEMBER [Measures].[S_Var] AS Var([Cities], [Measures].[Sales]) "
        ^ "MEMBER [Measures].[S_VarP] AS VarP([Cities], [Measures].[Sales]) "
        ^ "MEMBER [Measures].[S_Pct50] AS Percentile([Cities], [Measures].[Sales], 50) "
        ^ "MEMBER [Measures].[S_Rank] AS Rank([Geo].[Geo].[USA].[CA].[LA], [Cities], [Measures].[Sales]) "
        ^ "MEMBER [Measures].[S_Slope] AS LinRegSlope([Cities], [Measures].[Sales], [Measures].[Cost]) "
        ^ "MEMBER [Measures].[S_Inter] AS LinRegIntercept([Cities], [Measures].[Sales], [Measures].[Cost]) "
        ^ "MEMBER [Measures].[S_R2] AS LinRegR2([Cities], [Measures].[Sales], [Measures].[Cost]) "
        ^ "MEMBER [Measures].[S_Pt] AS LinRegPoint(300, [Cities], [Measures].[Sales], [Measures].[Cost]) "
        ^ "MEMBER [Measures].[S_LRVar] AS LinRegVariance([Cities], [Measures].[Sales], [Measures].[Cost]) "
        ^ "MEMBER [Measures].[S_Corr] AS Correlation([Cities], [Measures].[Sales], [Measures].[Cost]) "
        ^ "MEMBER [Measures].[S_Cov] AS Covariance([Cities], [Measures].[Sales], [Measures].[Cost]) "
        ^ "MEMBER [Measures].[S_CovN] AS CovarianceN([Cities], [Measures].[Sales], [Measures].[Cost]) "
        ^ "SELECT { "
        ^ "  [Measures].[S_Agg], [Measures].[S_Sum], [Measures].[S_Avg], [Measures].[S_Min], "
        ^ "  [Measures].[S_Max], [Measures].[S_CntInc], [Measures].[S_CntExc], [Measures].[S_DistCnt], "
        ^ "  [Measures].[S_Med], [Measures].[S_Stdev], [Measures].[S_StdevP], [Measures].[S_Var], "
        ^ "  [Measures].[S_VarP], [Measures].[S_Pct50], [Measures].[S_Rank], [Measures].[S_Slope], "
        ^ "  [Measures].[S_Inter], [Measures].[S_R2], [Measures].[S_Pt], [Measures].[S_LRVar], "
        ^ "  [Measures].[S_Corr], [Measures].[S_Cov], [Measures].[S_CovN] "
        ^ "} ON COLUMNS FROM [Sales]"
      val csStats = Cube.executeMdx c qStats

      (* Logical, numeric, string, metadata, Axis/Item/Value *)
      val qMisc =
        "WITH "
        ^ "MEMBER [Measures].[M_IIf] AS IIf(1 < 2, 10, 20) "
        ^ "MEMBER [Measures].[M_CaseS] AS CASE 2 WHEN 1 THEN 100 WHEN 2 THEN 200 ELSE 300 END "
        ^ "MEMBER [Measures].[M_CaseP] AS CASE WHEN 3 > 5 THEN 1 WHEN 3 > 1 THEN 42 ELSE 0 END "
        ^ "MEMBER [Measures].[M_Coal] AS CoalesceEmpty([Measures].[Sales], 0) "
        ^ "MEMBER [Measures].[M_IsEmp] AS IsEmpty(([Date].[Calendar].[2025-05], [Measures].[Sales])) "
        ^ "MEMBER [Measures].[M_IsAnc] AS IsAncestor([Geo].[Geo].[USA], [Geo].[Geo].[USA].[NY].[NYC]) "
        ^ "MEMBER [Measures].[M_IsLf] AS IsLeaf([Geo].[Geo].[USA].[NY].[NYC]) "
        ^ "MEMBER [Measures].[M_IsSib] AS IsSibling([Geo].[Geo].[USA].[NY].[NYC], [Geo].[Geo].[USA].[NY].[BUF]) "
        ^ "MEMBER [Measures].[M_IsGen] AS IsGeneration([Geo].[Geo].[USA].[NY].[NYC], 0) "
        ^ "MEMBER [Measures].[M_IsErr] AS IsError(1 / 0) "
        ^ "MEMBER [Measures].[M_Abs] AS Abs(-7.5) "
        ^ "MEMBER [Measures].[M_Round] AS Round(3.456, 2) "
        ^ "MEMBER [Measures].[M_Int] AS Int(3.9) "
        ^ "MEMBER [Measures].[M_Floor] AS Floor(-2.3) "
        ^ "MEMBER [Measures].[M_Ceil] AS Ceiling(2.3) "
        ^ "MEMBER [Measures].[M_Sqrt] AS Sqrt(16) "
        ^ "MEMBER [Measures].[M_Ln] AS Ln(1) "
        ^ "MEMBER [Measures].[M_Log10] AS Log10(1000) "
        ^ "MEMBER [Measures].[M_Exp] AS Exp(0) "
        ^ "MEMBER [Measures].[M_Pow] AS Power(2, 5) "
        ^ "MEMBER [Measures].[M_Prop] AS [Geo].[Geo].[USA].[NY].[NYC].Properties(\"pop\") "
        ^ "MEMBER [Measures].[M_UName] AS [Geo].[Geo].[USA].UniqueName "
        ^ "MEMBER [Measures].[M_Cap] AS [Geo].[Geo].[USA].Caption "
        ^ "MEMBER [Measures].[M_Ord] AS [Geo].[Geo].[All].Ordinal "
        ^ "MEMBER [Measures].[M_Key] AS [Geo].[Geo].[USA].Key "
        ^ "MEMBER [Measures].[M_StrMem] AS StrToMember(\"[Geo].[Geo].[Canada]\").Name "
        ^ "MEMBER [Measures].[M_StrSet] AS Count(StrToSet(\"{[Geo].[Geo].[USA], [Geo].[Geo].[Canada]}\")) "
        ^ "MEMBER [Measures].[M_StrTup] AS TupleToStr(StrToTuple(\"([Geo].[Geo].[USA])\")) "
        ^ "MEMBER [Measures].[M_SetStr] AS SetToStr({[Geo].[Geo].[USA]}) "
        ^ "MEMBER [Measures].[M_MemStr] AS MemberToStr([Geo].[Geo].[USA]) "
        ^ "MEMBER [Measures].[M_Item] AS {[Geo].[Geo].[USA], [Geo].[Geo].[Canada]}.Item(1).Item(0).Name "
        ^ "MEMBER [Measures].[M_Val] AS Value([Measures].[Sales]) "
        ^ "MEMBER [Measures].[M_Axis] AS Count(Axis(1)) "
        ^ "SELECT { "
        ^ "  [Measures].[M_IIf], [Measures].[M_CaseS], [Measures].[M_CaseP], [Measures].[M_Coal], "
        ^ "  [Measures].[M_IsEmp], [Measures].[M_IsAnc], [Measures].[M_IsLf], [Measures].[M_IsSib], "
        ^ "  [Measures].[M_IsGen], [Measures].[M_IsErr], [Measures].[M_Abs], [Measures].[M_Round], "
        ^ "  [Measures].[M_Int], [Measures].[M_Floor], [Measures].[M_Ceil], [Measures].[M_Sqrt], "
        ^ "  [Measures].[M_Ln], [Measures].[M_Log10], [Measures].[M_Exp], [Measures].[M_Pow], "
        ^ "  [Measures].[M_Prop], [Measures].[M_UName], [Measures].[M_Cap], [Measures].[M_Ord], "
        ^ "  [Measures].[M_Key], [Measures].[M_StrMem], [Measures].[M_StrSet], [Measures].[M_StrTup], "
        ^ "  [Measures].[M_SetStr], [Measures].[M_MemStr], [Measures].[M_Item], [Measures].[M_Val], "
        ^ "  [Measures].[M_Axis] "
        ^ "} ON COLUMNS, {[Geo].[Geo].[USA]} ON ROWS FROM [Sales]"
      val csMisc = Cube.executeMdx c qMisc
    in
      check ("Time intelligence (YTD, QTD, MTD, WTD, PeriodsToDate, ParallelPeriod, Opening/ClosingPeriod, LastPeriods, PeriodsBetween)",
             cellApprox (CellSet.valueAt (csTime, [0]), 750.0)   (* YTD *)
             andalso cellApprox (CellSet.valueAt (csTime, [1]), 750.0) (* QTD *)
             andalso cellApprox (CellSet.valueAt (csTime, [2]), 350.0) (* MTD *)
             andalso cellApprox (CellSet.valueAt (csTime, [3]), 750.0) (* PTD *)
             andalso cellApprox (CellSet.valueAt (csTime, [4]), 200.0) (* ParallelPeriod 2025-02 *)
             andalso CubeVal.toString (CellSet.valueAt (csTime, [5])) = "2026-01"
             andalso CubeVal.toString (CellSet.valueAt (csTime, [6])) = "2026-03"
             andalso cellApprox (CellSet.valueAt (csTime, [7]), 750.0) (* LastPeriods(2) *)
             andalso cellApprox (CellSet.valueAt (csTime, [8]), 750.0) (* PeriodsBetween *)
             andalso cellApprox (wtdV, 30.0));

      check ("Statistical & Regression functions (Aggregate..CovarianceN)",
             cellApprox (CellSet.valueAt (csStats, [0]), 2200.0)  (* Aggregate *)
             andalso cellApprox (CellSet.valueAt (csStats, [1]), 2200.0) (* Sum *)
             andalso cellApprox (CellSet.valueAt (csStats, [2]), 550.0)  (* Avg *)
             andalso cellApprox (CellSet.valueAt (csStats, [3]), 250.0)  (* Min *)
             andalso cellApprox (CellSet.valueAt (csStats, [4]), 850.0)  (* Max *)
             andalso cellApprox (CellSet.valueAt (csStats, [5]), 4.0)    (* Count INCLUDEEMPTY *)
             andalso cellApprox (CellSet.valueAt (csStats, [6]), 4.0)    (* Count EXCLUDEEMPTY *)
             andalso cellApprox (CellSet.valueAt (csStats, [7]), 4.0)    (* DistinctCount *)
             andalso cellApprox (CellSet.valueAt (csStats, [8]), 550.0)  (* Median *)
             andalso cellApprox (CellSet.valueAt (csStats, [9]), 258.19888974716116)
             andalso cellApprox (CellSet.valueAt (csStats, [10]), 223.60679774997897)
             andalso cellApprox (CellSet.valueAt (csStats, [11]), 66666.66666666667)
             andalso cellApprox (CellSet.valueAt (csStats, [12]), 50000.0)
             andalso cellApprox (CellSet.valueAt (csStats, [13]), 550.0) (* Percentile 50 *)
             andalso CubeVal.equal (CellSet.valueAt (csStats, [14]), CubeVal.VInt64 (Int64.fromInt 2)) (* Rank of LA=650 is #2 *)
             andalso cellApprox (CellSet.valueAt (csStats, [15]), 2.2320862396956245) (* LinRegSlope *)
             andalso cellApprox (CellSet.valueAt (csStats, [16]), ~102.88522511097017) (* LinRegIntercept *)
             andalso cellApprox (CellSet.valueAt (csStats, [17]), 0.982117945466075) (* LinRegR2 *)
             andalso cellApprox (CellSet.valueAt (csStats, [18]), 566.7406467977172) (* LinRegPoint(300) *)
             andalso cellApprox (CellSet.valueAt (csStats, [19]), 1788.2054533925148) (* LinRegVariance *)
             andalso cellApprox (CellSet.valueAt (csStats, [20]), 0.9910186403222065) (* Correlation *)
             andalso cellApprox (CellSet.valueAt (csStats, [21]), 22000.0) (* Covariance *)
             andalso cellApprox (CellSet.valueAt (csStats, [22]), 29333.333333333332)); (* CovarianceN *)

      check ("Logical, numeric, string, metadata, Axis/Item/Value",
             cellApprox (CellSet.valueAt (csMisc, [0, 0]), 10.0)
             andalso cellApprox (CellSet.valueAt (csMisc, [1, 0]), 200.0)
             andalso cellApprox (CellSet.valueAt (csMisc, [2, 0]), 42.0)
             andalso cellApprox (CellSet.valueAt (csMisc, [3, 0]), 1350.0)
             andalso CubeVal.toBoolOpt (CellSet.valueAt (csMisc, [4, 0])) = SOME true
             andalso CubeVal.toBoolOpt (CellSet.valueAt (csMisc, [5, 0])) = SOME true
             andalso CubeVal.toBoolOpt (CellSet.valueAt (csMisc, [6, 0])) = SOME true
             andalso CubeVal.toBoolOpt (CellSet.valueAt (csMisc, [7, 0])) = SOME true
             andalso CubeVal.toBoolOpt (CellSet.valueAt (csMisc, [8, 0])) = SOME true
             andalso CubeVal.toBoolOpt (CellSet.valueAt (csMisc, [9, 0])) = SOME true
             andalso cellApprox (CellSet.valueAt (csMisc, [10, 0]), 7.5)
             andalso cellApprox (CellSet.valueAt (csMisc, [11, 0]), 3.46)
             andalso cellApprox (CellSet.valueAt (csMisc, [12, 0]), 3.0)
             andalso cellApprox (CellSet.valueAt (csMisc, [13, 0]), ~3.0)
             andalso cellApprox (CellSet.valueAt (csMisc, [14, 0]), 3.0)
             andalso cellApprox (CellSet.valueAt (csMisc, [15, 0]), 4.0)
             andalso cellApprox (CellSet.valueAt (csMisc, [16, 0]), 0.0)
             andalso cellApprox (CellSet.valueAt (csMisc, [17, 0]), 3.0)
             andalso cellApprox (CellSet.valueAt (csMisc, [18, 0]), 1.0)
             andalso cellApprox (CellSet.valueAt (csMisc, [19, 0]), 32.0)
             andalso cellApprox (CellSet.valueAt (csMisc, [20, 0]), 800.0)
             andalso CubeVal.toString (CellSet.valueAt (csMisc, [21, 0])) = "[Geo].[Geo].[USA]"
             andalso CubeVal.toString (CellSet.valueAt (csMisc, [22, 0])) = "USA"
             andalso cellApprox (CellSet.valueAt (csMisc, [23, 0]), 0.0)
             andalso CubeVal.toString (CellSet.valueAt (csMisc, [24, 0])) = "USA"
             andalso CubeVal.toString (CellSet.valueAt (csMisc, [25, 0])) = "Canada"
             andalso cellApprox (CellSet.valueAt (csMisc, [26, 0]), 2.0)
             andalso String.isSubstring "[Geo].[Geo].[USA]" (CubeVal.toString (CellSet.valueAt (csMisc, [27, 0])))
             andalso String.isSubstring "[Geo].[Geo].[USA]" (CubeVal.toString (CellSet.valueAt (csMisc, [28, 0])))
             andalso CubeVal.toString (CellSet.valueAt (csMisc, [29, 0])) = "[Geo].[Geo].[USA]"
             andalso CubeVal.toString (CellSet.valueAt (csMisc, [30, 0])) = "Canada"
             andalso cellApprox (CellSet.valueAt (csMisc, [31, 0]), 1350.0)
             andalso cellApprox (CellSet.valueAt (csMisc, [32, 0]), 1.0))
    end

  fun testDialectSsasVsMondrian3 () =
    let
      val (cSsas, _) = makeFixtureCube ()
      val cMondrian = Cube.withDialect CubeSchema.DialectMondrian3 cSsas
      val mdx =
        "SELECT {[Measures].[Sales]} ON COLUMNS, "
        ^ "CrossJoin([Product].[ByCategory].[Category].Members, [Product].[ByBrand].[Brand].Members) ON ROWS "
        ^ "FROM [Sales]"
      val csSsas = Cube.executeMdx cSsas mdx
      val csMon = Cube.executeMdx cMondrian mdx
      val nSsas = Vector.length (#positions (CellSet.axisAt (csSsas, 1)))
      val nMon = Vector.length (#positions (CellSet.axisAt (csMon, 1)))

      (* Regression: multi-hierarchy dimension must evaluate ALL active hierarchies in cell coords,
         not drop one in favor of the alphabetically-first hierarchy *)
      val csWhereMultiHier =
        Cube.executeMdx cSsas
          ("SELECT {[Measures].[Sales]} ON COLUMNS, {[Product].[ByCategory].[Category].Members} ON ROWS "
           ^ "FROM [Sales] WHERE ([Product].[ByBrand].[Brand].[Alpha])")
      val csSubMultiHier =
        Cube.executeMdx cSsas
          ("SELECT {[Measures].[Sales]} ON COLUMNS, "
           ^ "{[Product].[ByCategory].[All], [Product].[ByCategory].[Category].[Bikes], [Product].[ByCategory].[Subcategory].[Road]} ON ROWS "
           ^ "FROM (SELECT {[Product].[ByCategory].[Subcategory].[Road]} ON COLUMNS FROM [Sales])")

      (* Regression: multi-hierarchy on-demand fallback under WHERE slicer + cache scope isolation *)
      val csOnDemandWhere =
        Cube.executeMdx cSsas
          ("WITH "
           ^ "MEMBER [Measures].[AllBrandSales] AS ([Product].[ByBrand].[All], [Measures].[Sales]) "
           ^ "MEMBER [Measures].[DynCost] AS StrToMember(\"[Measures].[Cost]\").Value "
           ^ "SELECT {[Measures].[AllBrandSales], [Measures].[DynCost], [Measures].[Sales]} ON COLUMNS, "
           ^ "{[Product].[ByCategory].[All], [Product].[ByCategory].[Category].[Bikes], [Product].[ByCategory].[Category].[Clothing]} ON ROWS "
           ^ "FROM [Sales] WHERE ([Product].[ByBrand].[Brand].[Alpha])")
    in
      check ("DialectSsas auto-exists prunes (Bikes,Beta) and (Clothing,Alpha) while DialectMondrian3 keeps 2x2=4",
             nSsas = 2 andalso nMon = 4);
      check ("DialectMondrian3 impossible cross-hierarchy tuples evaluate to Empty",
             cellApprox (CellSet.valueAt (csMon, [0, 0]), 700.0)
             andalso CubeVal.isEmpty (CellSet.valueAt (csMon, [0, 1]))
             andalso CubeVal.isEmpty (CellSet.valueAt (csMon, [0, 2]))
             andalso cellApprox (CellSet.valueAt (csMon, [0, 3]), 1500.0));
      check ("Multi-hierarchy WHERE slicer on ByBrand filters ByCategory rows",
             cellApprox (CellSet.valueAt (csWhereMultiHier, [0, 0]), 700.0)
             andalso CubeVal.isEmpty (CellSet.valueAt (csWhereMultiHier, [0, 1])));
      check ("Multi-hierarchy FromSubselect restricts ByCategory rollup to Road=250",
             cellApprox (CellSet.valueAt (csSubMultiHier, [0, 0]), 250.0)
             andalso cellApprox (CellSet.valueAt (csSubMultiHier, [0, 1]), 250.0)
             andalso cellApprox (CellSet.valueAt (csSubMultiHier, [0, 2]), 250.0));
      check ("Multi-hierarchy on-demand fallback under WHERE respects slicer and isolates cache scope",
             cellApprox (CellSet.valueAt (csOnDemandWhere, [0, 0]), 2200.0)
             andalso cellApprox (CellSet.valueAt (csOnDemandWhere, [1, 0]), 420.0)
             andalso cellApprox (CellSet.valueAt (csOnDemandWhere, [2, 0]), 700.0)
             andalso cellApprox (CellSet.valueAt (csOnDemandWhere, [0, 1]), 700.0)
             andalso cellApprox (CellSet.valueAt (csOnDemandWhere, [1, 1]), 420.0)
             andalso cellApprox (CellSet.valueAt (csOnDemandWhere, [2, 1]), 700.0)
             andalso cellApprox (CellSet.valueAt (csOnDemandWhere, [0, 2]), 1500.0)
             andalso CubeVal.isEmpty (CellSet.valueAt (csOnDemandWhere, [1, 2]))
             andalso CubeVal.isEmpty (CellSet.valueAt (csOnDemandWhere, [2, 2])))
    end

  fun testAuditMdxRegressions () =
    let
      val (c, _) = makeFixtureCube ()

      (* 1. Strict numeric literals (Basis "1.e5" quirk, trailing dot, negative exponents) & PROPERTIES shorthand *)
      val lit1 = evalScalarMdx (c, "", "1.e5 + 1. + 1.E-2 + .5e2", "")
      val qPropShort = MdxParse.parseSelect "SELECT {[Measures].[Sales]} PROPERTIES [Geo].[Geo].[City] ON COLUMNS FROM [Sales]"
      val _ = qPropShort

      (* 2. Hierarchical Order DESC preserves parent subtrees while sorting siblings; BDESC breaks hierarchy *)
      val csOrderHier =
        Cube.executeMdx c
          ("SELECT {[Measures].[Sales]} ON COLUMNS, "
           ^ "Order({[Geo].[Geo].[USA].[NY].[NYC], [Geo].[Geo].[Canada].[ON].[TOR], [Geo].[Geo].[USA].[CA].[LA], [Geo].[Geo].[USA].[NY].[BUF]}, "
           ^ "[Measures].[Sales], DESC) ON ROWS FROM [Sales]")
      val csOrderBreak =
        Cube.executeMdx c
          ("SELECT {[Measures].[Sales]} ON COLUMNS, "
           ^ "Order({[Geo].[Geo].[USA].[NY].[NYC], [Geo].[Geo].[Canada].[ON].[TOR], [Geo].[Geo].[USA].[CA].[LA], [Geo].[Geo].[USA].[NY].[BUF]}, "
           ^ "[Measures].[Sales], BDESC) ON ROWS FROM [Sales]")
      fun rowNames cs =
        List.map (fn (p : CellSet.axis_pos) => #name (List.hd (#members p)))
          (vecToList (#positions (CellSet.axisAt (cs, 1))))
      val hierNames = rowNames csOrderHier
      val breakNames = rowNames csOrderBreak
      (* All 3 USA cities must be contiguous (not split by TOR), and within NY BUF (450) precedes NYC (250) *)
      val usaContiguous =
        (hierNames = ["TOR", "LA", "BUF", "NYC"])
        orelse (hierNames = ["LA", "BUF", "NYC", "TOR"])
        orelse (hierNames = ["BUF", "NYC", "LA", "TOR"])
        orelse (hierNames = ["TOR", "BUF", "NYC", "LA"])

      (* 3. NonEmptyCrossJoin with trailing projection count k = 1 *)
      val csNecj1 =
        Cube.executeMdx c
          "SELECT {[Measures].[Sales]} ON COLUMNS, NonEmptyCrossJoin([Geo].[Geo].[Country].Members, {[Product].[ByCategory].[Bikes]}, 1) ON ROWS FROM [Sales]"
      val necj1Rows = rowNames csNecj1

      (* 4. Generate context-dependent string & DistinctCount over strings *)
      val genStr = evalScalarMdx (c, "", "Generate({[Geo].[Geo].[USA].[NY].[NYC], [Geo].[Geo].[USA].[NY].[BUF]}, [Geo].[Geo].CurrentMember.Name)", "")
      val distStates = evalScalarMdx (c, "", "DistinctCount([Geo].[Geo].[City].Members, [Geo].[Geo].CurrentMember.Parent.Name)", "")

      (* 5. Multi-member single-hierarchy WHERE slicer sums NYC (250) + BUF (450) = 700 *)
      val csMultiWhere =
        Cube.executeMdx c
          "SELECT {[Measures].[Sales]} ON COLUMNS FROM [Sales] WHERE {[Geo].[Geo].[USA].[NY].[NYC], [Geo].[Geo].[USA].[NY].[BUF]}"

      (* 6. Numeric edge cases: Round negative digits / huge digits, Sqrt/Ln errors, TopPercent(0/neg), BinNe *)
      val rNegDig = evalScalarMdx (c, "", "Round(1234, -2)", "")
      val rHugeDig = evalScalarMdx (c, "", "Round(3.456, 500)", "")
      val rSqrtNeg = evalScalarMdx (c, "", "Sqrt(-1)", "")
      val rLnZero = evalScalarMdx (c, "", "Ln(0)", "")
      val rTopPctZero = evalScalarMdx (c, "", "Count(TopPercent([Geo].[Geo].[City].Members, 0, [Measures].[Sales]))", "")
      val rNeMixed = evalScalarMdx (c, "", "1 <> \"abc\"", "")

      (* 7. Tight maxSetSize rejects CrossJoin & Generate cleanly *)
      val limTiny : CubeVal.limits = {
        maxCells = #maxCells CubeVal.defaultLimits,
        maxAxisTuples = #maxAxisTuples CubeVal.defaultLimits,
        maxRecursionDepth = #maxRecursionDepth CubeVal.defaultLimits,
        maxSetSize = 3,
        maxCuboidBytes = #maxCuboidBytes CubeVal.defaultLimits,
        maxWritebackLeaves = #maxWritebackLeaves CubeVal.defaultLimits,
        maxSchemaBytes = #maxSchemaBytes CubeVal.defaultLimits,
        maxXmlDepth = #maxXmlDepth CubeVal.defaultLimits
      }
      val cTiny = Cube.withLimits limTiny c
    in
      check ("strict numeric literals (1.e5 + 1. + 1.E-2 + .5e2 = 100051.01)",
             cellApprox (lit1, 100051.01));
      Expect.raises ("negative MAXROWS rejected by MdxParse",
        fn MdxParse.SyntaxError _ => true | _ => false,
        fn () => ignore (MdxParse.parse "DRILLTHROUGH MAXROWS -1 SELECT {[Measures].[Sales]} ON COLUMNS FROM [Sales]"));
      check ("hierarchical Order DESC keeps parent subtrees intact while BDESC sorts flat",
             usaContiguous andalso breakNames = ["TOR", "LA", "BUF", "NYC"]);
      check ("NonEmptyCrossJoin with count=1 filters by 2nd set and projects to 1st hierarchy (USA only has Bikes)",
             necj1Rows = ["USA"]);
      check ("Generate string evaluates per-tuple and DistinctCount counts distinct strings",
             CubeVal.toString genStr = "NYCBUF"
             andalso CubeVal.equal (distStates, CubeVal.VInt64 (Int64.fromInt 3)));
      check ("multi-member WHERE slicer sums all included members (NYC+BUF = 700)",
             cellApprox (CellSet.valueAt (csMultiWhere, [0]), 700.0));
      check ("Round(-2/500), Sqrt(-1), Ln(0), TopPercent(0), and mixed <> edge cases",
             CubeVal.equal (rNegDig, CubeVal.VInt64 (Int64.fromInt 1200))
             andalso cellApprox (rHugeDig, 3.456)
             andalso CubeVal.isError rSqrtNeg
             andalso CubeVal.isError rLnZero
             andalso CubeVal.equal (rTopPctZero, CubeVal.VInt64 (Int64.fromInt 0))
             andalso CubeVal.toBoolOpt rNeMixed = SOME true);
      Expect.raises ("DialectSsas CrossJoin over disjoint dims rejects > maxSetSize immediately",
        fn Cube.CubeError _ => true | _ => false,
        fn () => Cube.executeMdx cTiny
                   "SELECT {[Measures].[Sales]} ON COLUMNS, CrossJoin([Geo].[Geo].[City].Members, [Product].[ByCategory].[Item].Members) ON ROWS FROM [Sales]");
      Expect.raises ("Generate enforces incremental maxSetSize cap",
        fn Cube.CubeError _ => true | _ => false,
        fn () => Cube.executeMdx cTiny
                   "SELECT {[Measures].[Sales]} ON COLUMNS, Generate([Geo].[Geo].[Country].Members, Descendants([Geo].[Geo].CurrentMember, [Geo].[Geo].[City])) ON ROWS FROM [Sales]")
    end

  val tests =
    Test.describe "cube/mdx"
      [Test.it "MdxParse-MdxAst-roundtrip-precedence-and-limits" testParseAstRoundTripAndLimits,
       Test.it "CubeQuery-typed-DSL-parity" testCubeQueryParity,
       Test.it "MDX-set-algebra-and-hierarchy-navigation" testSetAndHierarchyFunctions,
       Test.it "MDX-time-intelligence-stats-and-scalar-functions" testTimeStatsAndScalarFunctions,
       Test.it "DialectSsas-auto-exists-vs-DialectMondrian3" testDialectSsasVsMondrian3,
       Test.it "audit-mdx-regressions" testAuditMdxRegressions]
end

structure CubeMdxMain = Main (struct val name = "cube/mdx" val tests = CubeMdxTest.tests end)
val () = CubeMdxMain.main ()
