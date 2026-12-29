(* libraries: test/unit collections calendar rational relation cube *)
(* Black-box unit tests for pass-based MDX cube scripts (CALCULATE, SCOPE,
   nested SCOPE, THIS, FREEZE), WITH MEMBER / WITH CELL CALCULATION / schema
   calcMembers, SOLVE_ORDER precedence & tie-breaking, VisualTotals,
   #CYCLE! cycle detection, and maxRecursionDepth #LIMIT!. *)
structure CubeScriptScopeTest =
struct
  val check = Expect.that

  fun approx (a : real, b : real) : bool =
    Real.abs (a - b) <= 1.0E~6 * Real.max (1.0, Real.max (Real.abs a, Real.abs b))

  fun cellApprox (v : CubeVal.cell_val, expected : real) : bool =
    case CubeVal.toRealOpt v of
      SOME r => approx (r, expected)
    | NONE => false

  fun ymd (y, m, d) = CivilDate.fromYmd {year = y, month = m, day = d}

  fun makeCubeWithCalc () : Cube.t =
    let
      val (timeDim, _) = CubeDim.buildTimeDimension {
        dimName = "Date", hierName = "Calendar",
        system = CalendarSystem.Gregorian,
        grains = [CalendarSystem.GrainYear, CalendarSystem.GrainMonth, CalendarSystem.GrainDay],
        range = DateRange.closed (ymd (2025, 1, 1), ymd (2026, 6, 30)),
        locale = NONE, hasAll = true
      }
      val cGeoId = RelCol.int "geo_id"
      val cCountry = RelCol.string "country"
      val cState = RelCol.string "state"
      val cCity = RelCol.string "city"
      val geoTbl = Rel.fromColumns [
        RelCol.fromList cGeoId   [1,     2,     3],
        RelCol.fromList cCountry ["USA", "USA", "Canada"],
        RelCol.fromList cState   ["NY",  "CA",  "ON"],
        RelCol.fromList cCity    ["NYC", "LA",  "TOR"]
      ]
      val hGeo = CubeDim.buildBalanced {
        dimName = "Geo", hierName = "Geo", hasAll = true, allCaption = "All",
        levels = [
          {name = "Country", keyCol = RelCol.any cCountry, nameCol = NONE, orderByCol = NONE,
           propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false},
          {name = "State", keyCol = RelCol.any cState, nameCol = NONE, orderByCol = NONE,
           propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false},
          {name = "City", keyCol = RelCol.any cGeoId, nameCol = SOME (RelCol.any cCity), orderByCol = NONE,
           propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}
        ],
        table = geoTbl
      }
      val geoDim = CubeDim.makeDimension {
        name = "Geo", keyCol = RelCol.any cGeoId, hierarchies = [hGeo], sourceTable = SOME geoTbl
      }

      val fDate = RelCol.date "date"
      val fGeo = RelCol.int "geo_id"
      val fSales = RelCol.real "sales"
      val fCost = RelCol.real "cost"
      val factRel = Rel.fromColumns [
        RelCol.fromList fDate [
          ymd (2025, 1, 1), ymd (2025, 1, 1), ymd (2025, 1, 1),
          ymd (2026, 1, 1), ymd (2026, 1, 1), ymd (2026, 1, 1),
          ymd (2026, 2, 1), ymd (2026, 3, 1), ymd (2026, 4, 1), ymd (2026, 5, 1)
        ],
        RelCol.fromList fGeo  [1, 2, 3, 1, 2, 3, 1, 1, 1, 1],
        RelCol.fromList fSales[100.0, 200.0, 50.0, 100.0, 200.0, 50.0, 10.0, 10.0, 10.0, 10.0],
        RelCol.fromList fCost [ 60.0, 120.0, 20.0,  60.0, 120.0, 20.0,  5.0,  5.0,  5.0,  5.0]
      ]

      val base = CubeSchema.starCube {
        name = "ScriptCube",
        factTable = "fact",
        dims = [
          CubeSchema.dimUsage {roleName = "Date", dimName = "Date", factKeyCol = "date", dimKeyCol = "date"},
          CubeSchema.dimUsage {roleName = "Geo", dimName = "Geo", factKeyCol = "geo_id", dimKeyCol = "geo_id"}
        ],
        measures = [
          CubeSchema.measure {name = "Sales", sourceCol = "sales", aggKind = CubeSchema.AggSum},
          CubeSchema.measure {name = "Cost", sourceCol = "cost", aggKind = CubeSchema.AggSum}
        ]
      }
      val schema : CubeSchema.cube_def = {
        name = #name base,
        description = #description base,
        measureGroups = #measureGroups base,
        calcMembers = [
          {
            uniqueName = "[Measures].[SchemaMargin]",
            formulaMdx = "[Measures].[Sales] - [Measures].[Cost]",
            solveOrder = 0,
            formatString = SOME "0.00",
            visible = true
          },
          {
            uniqueName = "[Geo].[Geo].[All].[TieGeo]",
            formulaMdx = "[Geo].[Geo].[USA] + [Geo].[Geo].[Canada]",
            solveOrder = 5,
            formatString = NONE,
            visible = true
          }
        ],
        namedSets = [],
        mdxScript = NONE,
        perspectives = [],
        defaultMeasure = #defaultMeasure base,
        defaultDialect = #defaultDialect base
      }
    in
      Cube.build {
        schema = schema,
        dimensions = [timeDim, geoDim],
        facts = [("ScriptCube", Cube.FactRel factRel)]
      }
    end

  fun testScopeNestedThisAndFreeze () =
    let
      val cBase = makeCubeWithCalc ()
      val script =
        "CALCULATE;\n"
        ^ "SCOPE ([Geo].[Geo].[USA]);\n"
        ^ "  THIS = THIS * 2;\n"
        ^ "  SCOPE ([Date].[Calendar].[2026]);\n"
        ^ "    THIS = 999;\n"
        ^ "  END SCOPE;\n"
        ^ "END SCOPE;\n"
        ^ "FREEZE (([Geo].[Geo].[USA], [Date].[Calendar].[2025], [Measures].[Sales]));"
      val cScript = Cube.withScript script cBase

      (* USA 2025 base = 100 + 200 = 300 -> pass 1 makes it 600 -> FREEZE preserves 600;
         USA 2026 -> nested pass 2 makes it 999;
         Canada 2025 -> untouched = 50 *)
      val cs =
        Cube.executeMdx cScript
          "SELECT {[Geo].[Geo].[USA], [Geo].[Geo].[Canada]} ON COLUMNS, {[Date].[Calendar].[2025], [Date].[Calendar].[2026]} ON ROWS FROM [ScriptCube] WHERE ([Measures].[Sales])"
    in
      check ("CALCULATE, nested SCOPE, THIS, and FREEZE evaluate in sequential passes",
             cellApprox (CellSet.valueAt (cs, [0, 0]), 600.0)
             andalso cellApprox (CellSet.valueAt (cs, [1, 0]), 50.0)
             andalso cellApprox (CellSet.valueAt (cs, [0, 1]), 999.0)
             andalso cellApprox (CellSet.valueAt (cs, [1, 1]), 50.0))
    end

  fun testSolveOrderAndTieBreaking () =
    let
      val cBase = makeCubeWithCalc ()
      val script =
        "CALCULATE;\n"
        ^ "SCOPE (([Geo].[Geo].[Canada], [Measures].[Sales]));\n"
        ^ "  THIS = 1000;\n"
        ^ "END SCOPE;"
      val cScript = Cube.withScript script cBase

      (* Test 1: SOLVE_ORDER precedence:
         MarginPct (solveOrder = 10) vs Margin (solveOrder = 1) vs SchemaMargin (solveOrder = 0).
         At Canada 2025: script sets Sales = 1000, Cost = 20.
         SchemaMargin (solveOrder 0) = 1000 - 20 = 980.
         WithCellCalc (solveOrder 20) overrides Sales on Canada 2025 -> 2000;
         WithMember MarginPct (solveOrder 10) uses Sales (2000) / 10 = 200,
         Wait: solveOrder 20 > solveOrder 10 > solveOrder 0! *)
      val qPrec =
        "WITH "
        ^ "MEMBER [Measures].[HalfSales] AS [Measures].[Sales] / 2, SOLVE_ORDER = 10 "
        ^ "CELL CALCULATION [BoostCanada] FOR (([Geo].[Geo].[Canada], [Measures].[Sales])) AS 2000, SOLVE_ORDER = 20 "
        ^ "SELECT {[Measures].[Sales], [Measures].[SchemaMargin], [Measures].[HalfSales]} ON COLUMNS "
        ^ "FROM [ScriptCube] WHERE ([Geo].[Geo].[Canada], [Date].[Calendar].[2025])"
      val csPrec = Cube.executeMdx cScript qPrec

      (* Test 2: Equal SOLVE_ORDER tie-breaking:
         (a) WITH CELL CALCULATION > WITH MEMBER > schema calcMembers > script SCOPE at equal solveOrder = 5
         (b) Two WITH MEMBERs on different axes at equal solveOrder = 5: COLUMNS axis wins over ROWS axis! *)
      val qTie1 =
        "WITH "
        ^ "MEMBER [Measures].[TieMeas] AS [Measures].[Sales] + 1, SOLVE_ORDER = 5 "
        ^ "CELL CALCULATION [TieCell] FOR ([Geo].[Geo].[All].[TieGeo], [Measures].[TieMeas]) AS 777, SOLVE_ORDER = 5 "
        ^ "SELECT {[Measures].[TieMeas]} ON COLUMNS, {[Geo].[Geo].[All].[TieGeo]} ON ROWS FROM [ScriptCube] WHERE ([Date].[Calendar].[2025])"
      val csTie1 = Cube.executeMdx cScript qTie1

      (* COLUMNS has [Measures].[ColWins] (SOLVE_ORDER=5 -> 111), ROWS has [Geo].[Geo].[All].[RowLoses] (SOLVE_ORDER=5 -> 222) *)
      val qTie2 =
        "WITH "
        ^ "MEMBER [Measures].[ColWins] AS 111, SOLVE_ORDER = 5 "
        ^ "MEMBER [Geo].[Geo].[All].[RowLoses] AS 222, SOLVE_ORDER = 5 "
        ^ "SELECT {[Measures].[ColWins]} ON COLUMNS, {[Geo].[Geo].[All].[RowLoses]} ON ROWS FROM [ScriptCube]"
      val csTie2 = Cube.executeMdx cScript qTie2

      (* Reverse axes: RowLoses on COLUMNS, ColWins on ROWS -> COLUMNS still wins (222)! *)
      val qTie3 =
        "WITH "
        ^ "MEMBER [Measures].[ColWins] AS 111, SOLVE_ORDER = 5 "
        ^ "MEMBER [Geo].[Geo].[All].[RowLoses] AS 222, SOLVE_ORDER = 5 "
        ^ "SELECT {[Geo].[Geo].[All].[RowLoses]} ON COLUMNS, {[Measures].[ColWins]} ON ROWS FROM [ScriptCube]"
      val csTie3 = Cube.executeMdx cScript qTie3
    in
      check ("SOLVE_ORDER precedence: WithCellCalc (20) > WithMember (10) > SchemaCalc (0) > Script",
             cellApprox (CellSet.valueAt (csPrec, [0]), 2000.0)
             andalso cellApprox (CellSet.valueAt (csPrec, [1]), 1980.0)
             andalso cellApprox (CellSet.valueAt (csPrec, [2]), 1000.0));

      check ("SOLVE_ORDER tie-breaking: WithCellCalc beats WithMember; COLUMNS beats ROWS",
             cellApprox (CellSet.valueAt (csTie1, [0, 0]), 777.0)
             andalso cellApprox (CellSet.valueAt (csTie2, [0, 0]), 111.0)
             andalso cellApprox (CellSet.valueAt (csTie3, [0, 0]), 222.0))
    end

  fun testVisualTotalsCycleAndDepthLimit () =
    let
      val cBase = makeCubeWithCalc ()

      (* VisualTotals({USA, NY}) -> USA shows NY only (100 + 100 + 40 = 240), not NY+CA (640) *)
      val csVis =
        Cube.executeMdx cBase
          "SELECT {[Measures].[Sales]} ON COLUMNS, VisualTotals({[Geo].[Geo].[USA], [Geo].[Geo].[USA].[NY]}) ON ROWS FROM [ScriptCube]"

      (* Mutual cycle -> #CYCLE! *)
      val csCycle =
        Cube.executeMdx cBase
          "WITH MEMBER [Measures].[A] AS [Measures].[B] + 1 MEMBER [Measures].[B] AS [Measures].[A] + 1 SELECT {[Measures].[A]} ON COLUMNS FROM [ScriptCube]"

      (* Depth limit -> #LIMIT! *)
      val lim3 : CubeVal.limits = {
        maxCells = #maxCells CubeVal.defaultLimits,
        maxAxisTuples = #maxAxisTuples CubeVal.defaultLimits,
        maxRecursionDepth = 3,
        maxSetSize = #maxSetSize CubeVal.defaultLimits,
        maxCuboidBytes = #maxCuboidBytes CubeVal.defaultLimits,
        maxWritebackLeaves = #maxWritebackLeaves CubeVal.defaultLimits,
        maxSchemaBytes = #maxSchemaBytes CubeVal.defaultLimits,
        maxXmlDepth = #maxXmlDepth CubeVal.defaultLimits
      }
      val cLim = Cube.withLimits lim3 cBase
      val csLim =
        Cube.executeMdx cLim
          ("WITH MEMBER [Measures].[RunTot] AS "
           ^ "IIf([Date].[Calendar].CurrentMember.Name = \"2026-01\", [Measures].[Sales], "
           ^ "([Date].[Calendar].CurrentMember.PrevMember, [Measures].[RunTot]) + [Measures].[Sales]) "
           ^ "SELECT {[Measures].[RunTot]} ON COLUMNS FROM [ScriptCube] WHERE ([Date].[Calendar].[2026-05], [Geo].[Geo].[USA].[NY].[NYC])")
      val vCyc = CellSet.valueAt (csCycle, [0])
      val vLim = CellSet.valueAt (csLim, [0])

      (* VisualTotals memoization isolation: cellMemoRef must not leak values across different visMaps *)
      val qVtMemoFwd =
        "WITH MEMBER [Measures].[UsaSales] AS ([Geo].[Geo].[USA], [Measures].[Sales]) "
        ^ "MEMBER [Measures].[DirectAtNY] AS ([Geo].[Geo].[USA].[NY], [Measures].[UsaSales]) "
        ^ "MEMBER [Measures].[VtSum] AS Sum(VisualTotals({[Geo].[Geo].[USA], [Geo].[Geo].[USA].[NY]}), [Measures].[UsaSales]) "
        ^ "SELECT {[Measures].[DirectAtNY], [Measures].[VtSum]} ON COLUMNS FROM [ScriptCube]"
      val qVtMemoRev =
        "WITH MEMBER [Measures].[UsaSales] AS ([Geo].[Geo].[USA], [Measures].[Sales]) "
        ^ "MEMBER [Measures].[DirectAtNY] AS ([Geo].[Geo].[USA].[NY], [Measures].[UsaSales]) "
        ^ "MEMBER [Measures].[VtSum] AS Sum(VisualTotals({[Geo].[Geo].[USA], [Geo].[Geo].[USA].[NY]}), [Measures].[UsaSales]) "
        ^ "SELECT {[Measures].[VtSum], [Measures].[DirectAtNY]} ON COLUMNS FROM [ScriptCube]"
      val csVtFwd = Cube.executeMdx cBase qVtMemoFwd
      val csVtRev = Cube.executeMdx cBase qVtMemoRev
    in
      check ("VisualTotals sums only included children under parent",
             cellApprox (CellSet.valueAt (csVis, [0, 0]), 240.0)
             andalso cellApprox (CellSet.valueAt (csVis, [0, 1]), 240.0));

      check ("VisualTotals memoization is order-independent and does not leak visMap across cells",
             cellApprox (CellSet.valueAt (csVtFwd, [0]), 640.0)
             andalso cellApprox (CellSet.valueAt (csVtFwd, [1]), 880.0)
             andalso cellApprox (CellSet.valueAt (csVtRev, [0]), 880.0)
             andalso cellApprox (CellSet.valueAt (csVtRev, [1]), 640.0));

      check ("mutual cycle produces #CYCLE! (Cycle)",
             (case vCyc of CubeVal.VError (CubeVal.Cycle _) => true | _ => false)
             andalso CubeVal.toString vCyc = "#CYCLE!");

      check ("exceeding maxRecursionDepth produces #LIMIT! (LimitExceeded)",
             (case vLim of CubeVal.VError (CubeVal.LimitExceeded _) => true | _ => false)
             andalso CubeVal.toString vLim = "#LIMIT!")
    end

  fun testAuditCalcCellAndVisualTotalsRegressions () =
    let
      val cBase = makeCubeWithCalc ()

      (* 1. WITH CELL CALCULATION CONDITION referencing target cell does not stack-overflow or #CYCLE! *)
      val csCellCalcCond =
        Cube.executeMdx cBase
          ("WITH CELL CALCULATION [DoubleBig] FOR ([Measures].[Sales]) AS [Measures].[Sales] * 2, "
           ^ "CONDITION = [Measures].[Sales] >= 100 "
           ^ "SELECT {[Measures].[Sales]} ON COLUMNS, {[Geo].[Geo].[USA].[NY], [Geo].[Geo].[Canada].[ON]} ON ROWS "
           ^ "FROM [ScriptCube] WHERE ([Date].[Calendar].[2025])")

      (* 2. 3-level nested VisualTotals({All, USA, NY}) propagates NY-only total (240) up to All AND USA *)
      val csVt3 =
        Cube.executeMdx cBase
          "SELECT {[Measures].[Sales]} ON COLUMNS, VisualTotals({[Geo].[Geo].[All], [Geo].[Geo].[USA], [Geo].[Geo].[USA].[NY]}) ON ROWS FROM [ScriptCube]"

      (* 3. VisualTotals with calculated ratio measure computes ratio of visual totals, NOT sum of child ratios *)
      (* In 2025: NY has Sales=100, Cost=60 (ratio=0.4); CA has Sales=200, Cost=120; Canada/ON has Sales=50, Cost=20 (ratio=0.6).
         VisualTotals({All, NY, ON}): Sales=150, Cost=80 -> MarginPct = 70/150 = 0.466666..., NOT 0.4 + 0.6 = 1.0! *)
      val csVtRatio =
        Cube.executeMdx cBase
          ("WITH MEMBER [Measures].[MarginPct] AS ([Measures].[Sales] - [Measures].[Cost]) / [Measures].[Sales] "
           ^ "SELECT {[Measures].[MarginPct]} ON COLUMNS, "
           ^ "VisualTotals({[Geo].[Geo].[All], [Geo].[Geo].[USA].[NY], [Geo].[Geo].[Canada].[ON]}) ON ROWS "
           ^ "FROM [ScriptCube] WHERE ([Date].[Calendar].[2025])")

      (* 4. CREATE MEMBER CURRENTCUBE.[Measures].[X] and query WITH MEMBER shadowing schema calc member *)
      val cScriptCm =
        Cube.withScript "CALCULATE; CREATE MEMBER CURRENTCUBE.[Measures].[Bonus] AS [Measures].[Sales] + 5;" cBase
      val csShadow =
        Cube.executeMdx cScriptCm
          ("WITH MEMBER [Measures].[SchemaMargin] AS 1234 "
           ^ "MEMBER [Geo].[Geo].[All].[TieGeo] AS [Geo].[Geo].[Canada] * 3 "
           ^ "SELECT {[Measures].[SchemaMargin], [Measures].[Sales], [Measures].[Bonus]} ON COLUMNS, "
           ^ "{[Geo].[Geo].[All].[TieGeo], [Geo].[Geo].[Canada]} ON ROWS "
           ^ "FROM [ScriptCube] WHERE ([Date].[Calendar].[2025])")
    in
      check ("WITH CELL CALCULATION CONDITION self-reference doubles NY (100->200) and skips ON (50)",
             cellApprox (CellSet.valueAt (csCellCalcCond, [0, 0]), 200.0)
             andalso cellApprox (CellSet.valueAt (csCellCalcCond, [0, 1]), 50.0));
      check ("3-level nested VisualTotals propagates child restriction up to All (240, 240, 240)",
             cellApprox (CellSet.valueAt (csVt3, [0, 0]), 240.0)
             andalso cellApprox (CellSet.valueAt (csVt3, [0, 1]), 240.0)
             andalso cellApprox (CellSet.valueAt (csVt3, [0, 2]), 240.0));
      check ("VisualTotals with calculated ratio evaluates Sales/Cost at visual parent (70/150, not 0.4+0.6)",
             cellApprox (CellSet.valueAt (csVtRatio, [0, 0]), 70.0 / 150.0)
             andalso cellApprox (CellSet.valueAt (csVtRatio, [0, 1]), 0.4)
             andalso cellApprox (CellSet.valueAt (csVtRatio, [0, 2]), 0.6));
      (* SchemaMargin (WITH, axis 0) beats TieGeo (WITH, axis 1) -> 1234;
         Sales at shadowed TieGeo = Canada(50) * 3 = 150 (NOT schema USA+Canada=350);
         Bonus (script priority 2) at Canada = 55; at TieGeo (query priority 3) = Bonus(Canada)*3 = 165 *)
      check ("CREATE MEMBER CURRENTCUBE and query WITH MEMBER shadowing schema calc members",
             cellApprox (CellSet.valueAt (csShadow, [0, 0]), 1234.0)
             andalso cellApprox (CellSet.valueAt (csShadow, [1, 0]), 150.0)
             andalso cellApprox (CellSet.valueAt (csShadow, [2, 0]), 165.0)
             andalso cellApprox (CellSet.valueAt (csShadow, [2, 1]), 55.0))
    end

  val tests =
    Test.describe "cube/script_scope"
      [Test.it "CALCULATE-nested-SCOPE-THIS-and-FREEZE" testScopeNestedThisAndFreeze,
       Test.it "SOLVE_ORDER-precedence-and-tie-breaking" testSolveOrderAndTieBreaking,
       Test.it "VisualTotals-cycle-and-maxRecursionDepth" testVisualTotalsCycleAndDepthLimit,
       Test.it "audit-cellcalc-nested-visualtotals-and-shadowing" testAuditCalcCellAndVisualTotalsRegressions]
end

structure CubeScriptScopeMain = Main (struct val name = "cube/script_scope" val tests = CubeScriptScopeTest.tests end)
val () = CubeScriptScopeMain.main ()
