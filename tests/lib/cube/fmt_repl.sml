(* libraries: test/unit collections pretty unicode csv rational relation cube *)
(* Black-box unit and regression tests for CubeFmt (0D/1D/2D/3D stacked
   multi-level pivot grids, UTF-8 DisplayWidth alignment, Unicode vs ASCII
   borders, maxRows/maxCols/maxCellWidth elision, indentHierarchy,
   cubeSummaryToString, RFC 4180 toCsvString) and CubeRepl (prettyCube,
   prettyCellSet, prettyStmt, prettyPlan at depth 0 and >0, ref toggling). *)
structure CubeFmtReplTest =
struct
  val check = Expect.that

  fun hasSub (needle : string) (hay : string) : bool =
    String.isSubstring needle hay

  fun splitLines (s : string) : string list =
    List.filter (fn l => l <> "") (String.fields (fn c => c = #"\n") s)

  fun prettyContains (needle : string) (p : Compiler.pretty) : bool =
    let
      fun walk (Compiler.PrettyString s) = hasSub needle s
        | walk (Compiler.PrettyStringWithWidth (s, _)) = hasSub needle s
        | walk (Compiler.PrettyBlock (_, _, _, children)) = List.exists walk children
        | walk Compiler.PrettyLineBreak = false
        | walk (Compiler.PrettyBreak _) = false
    in
      walk p
    end

  fun buildFmtFixture () =
    let
      (* UTF-8 wide + accented + comma-containing member names *)
      val cGeoKey = RelCol.string "geo_key"
      val cReg = RelCol.string "region"
      val cCity = RelCol.string "city"
      val geoTbl =
        Rel.fromColumns [
          RelCol.fromList cGeoKey ["TYO", "OSA", "PAR", "NYC", "BOS"],
          RelCol.fromList cReg ["Asia", "Asia", "Europe", "Americas", "Americas"],
          RelCol.fromList cCity ["\230\157\177\228\186\172" (* 東京 *),
                                 "\229\164\167\233\152\170" (* 大阪 *),
                                 "caf\195\169, Paris" (* café, Paris *),
                                 "New \"York\"",
                                 "Boston"]
        ]
      val geoHier =
        CubeDim.buildBalanced {
          dimName = "Geo",
          hierName = "Geo",
          hasAll = true,
          allCaption = "All",
          levels = [
            {name = "Region", keyCol = RelCol.any cReg, nameCol = NONE,
             orderByCol = NONE, propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false},
            {name = "City", keyCol = RelCol.any cGeoKey, nameCol = SOME (RelCol.any cCity),
             orderByCol = NONE, propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}
          ],
          table = geoTbl
        }
      val geoDim =
        CubeDim.makeDimension {
          name = "Geo",
          keyCol = RelCol.any cGeoKey,
          hierarchies = [geoHier],
          sourceTable = SOME geoTbl
        }

      val cChan = RelCol.string "chan"
      val chanTbl = Rel.fromColumns [RelCol.fromList cChan ["Web", "Retail"]]
      val chanHier =
        CubeDim.buildBalanced {
          dimName = "Chan",
          hierName = "Chan",
          hasAll = true,
          allCaption = "All",
          levels = [{name = "Channel", keyCol = RelCol.any cChan, nameCol = NONE,
                     orderByCol = NONE, propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}],
          table = chanTbl
        }
      val chanDim =
        CubeDim.makeDimension {
          name = "Chan",
          keyCol = RelCol.any cChan,
          hierarchies = [chanHier],
          sourceTable = SOME chanTbl
        }

      val factRel =
        Rel.fromColumns [
          RelCol.fromList cGeoKey ["TYO", "OSA", "PAR", "NYC", "BOS"],
          RelCol.fromList cChan ["Web", "Retail", "Web", "Retail", "Web"],
          RelCol.fromList (RelCol.real "sales") [100.0, 200.0, 50.0, 300.0, 40.0],
          RelCol.fromList (RelCol.real "cost") [60.0, 120.0, 50.0, 150.0, 0.0]
        ]

      val mSales = CubeSchema.withFormat ("$#,##0.00",
                     CubeSchema.measure {name = "Sales", sourceCol = "sales", aggKind = CubeSchema.AggSum})
      val mCost = CubeSchema.measure {name = "Cost", sourceCol = "cost", aggKind = CubeSchema.AggSum}
      val schema : CubeSchema.cube_def = {
        name = "GlobalSales",
        description = "Global Sales Cube",
        measureGroups = [{
          name = "SalesMG",
          factTable = "fact_sales",
          dimUsages = [
            CubeSchema.dimUsage {roleName = "Geo", dimName = "Geo", factKeyCol = "geo_key", dimKeyCol = "geo_key"},
            CubeSchema.dimUsage {roleName = "Chan", dimName = "Chan", factKeyCol = "chan", dimKeyCol = "chan"}
          ],
          measures = [mSales, mCost],
          ignoreUnrelatedDims = false
        }],
        calcMembers = [{
          uniqueName = "[Measures].[Ratio]",
          formulaMdx = "[Measures].[Sales] / [Measures].[Cost]",
          solveOrder = 5,
          formatString = SOME "0.00",
          visible = true
        }],
        namedSets = [],
        mdxScript = NONE,
        perspectives = [],
        defaultMeasure = SOME "Sales",
        defaultDialect = CubeSchema.DialectSsas
      }

      val cube =
        Cube.buildWithOptions {
          mode = CubeStore.ModeHolap,
          dialect = CubeSchema.DialectSsas,
          limits = CubeVal.defaultLimits,
          autoAdviseCuboids = true,
          maxAutoCuboids = 4,
          denseThreshold = 0.25
        } {
          schema = schema,
          dimensions = [geoDim, chanDim],
          facts = [("SalesMG", Cube.FactRel factRel)]
        }
    in
      cube
    end

  (* ---- 1. CubeFmt: 0D/1D/2D/3D, UTF-8 DisplayWidth, borders, elision, summary, CSV ---- *)
  fun testCubeFmt () =
    let
      val cube = buildFmtFixture ()

      (* 0D scalar *)
      val cs0D = Cube.executeMdx cube "SELECT FROM [GlobalSales] WHERE ([Measures].[Sales])"
      val s0D = CubeFmt.cellSetToString cs0D
      val cs0DEmpty =
        CellSet.make {
          cubeName = "GlobalSales",
          slicer = [],
          axes = Vector.fromList [],
          cells = Vector.fromList [{ordinal = 0, coords = [], value = CubeVal.Empty,
                                    formatted = "", formatString = NONE, solveOrder = 0}],
          stats = {molapHits = 0, rolapRelBatches = 0, rolapSqliteBatches = 0, sqliteRowsFetched = 0,
                   calcPasses = 0, cellsEvaluated = 1, cellsNonEmpty = 0, pushedSqls = []}
        }
      val s0DEmpty = CubeFmt.cellSetToString cs0DEmpty
      val csEmptyAxis =
        CellSet.make {
          cubeName = "GlobalSales",
          slicer = [],
          axes = Vector.fromList [{axisId = MdxAst.AxisColumns, hierarchies = [], positions = Vector.fromList []}],
          cells = Vector.fromList [],
          stats = {molapHits = 0, rolapRelBatches = 0, rolapSqliteBatches = 0, sqliteRowsFetched = 0,
                   calcPasses = 0, cellsEvaluated = 0, cellsNonEmpty = 0, pushedSqls = []}
        }
      val sEmptyAxis = CubeFmt.cellSetToString csEmptyAxis

      (* 1D vector *)
      val cs1D = Cube.executeMdx cube "SELECT {[Measures].[Sales], [Measures].[Cost], [Measures].[Ratio]} ON COLUMNS FROM [GlobalSales]"
      val s1D = CubeFmt.cellSetToString cs1D

      (* 2D stacked multi-level pivot: 2 hierarchies on COLUMNS, hierarchy levels on ROWS *)
      val cs2D =
        Cube.executeMdx cube
          "SELECT CrossJoin({[Chan].[Chan].[Channel].[Web], [Chan].[Chan].[Channel].[Retail]}, {[Measures].[Sales], [Measures].[Ratio]}) ON COLUMNS, {[Geo].[Geo].[All], [Geo].[Geo].[Region].[Asia], [Geo].[Geo].[City].&[TYO], [Geo].[Geo].[City].&[OSA], [Geo].[Geo].[City].&[PAR], [Geo].[Geo].[City].&[NYC], [Geo].[Geo].[City].&[BOS]} ON ROWS FROM [GlobalSales]"
      val s2DUni = CubeFmt.cellSetToString cs2D
      val s2DAscii =
        CubeFmt.cellSetToStringWith {
          maxRows = 24, maxCols = 12, maxCellWidth = 28,
          ascii = true, showSlicer = true, showStats = true,
          indentHierarchy = true, emptyText = "-"
        } cs2D
      val s2DElided =
        CubeFmt.cellSetToStringWith {
          maxRows = 3, maxCols = 2, maxCellWidth = 8,
          ascii = true, showSlicer = false, showStats = false,
          indentHierarchy = false, emptyText = ""
        } cs2D

      (* Extract grid lines (starting with Unicode box char │ or ┌ or ├ or └) and verify DisplayWidth equality *)
      fun isBoxLine s =
        String.size s > 0 andalso
        (hasSub "\226\148" s)
      val uniGridLines = List.filter isBoxLine (splitLines s2DUni)
      val uniWidths = List.map DisplayWidth.columns uniGridLines
      val allSameWidth =
        case uniWidths of
          [] => false
        | w0 :: ws => List.all (fn w => w = w0) ws

      (* Verify indentHierarchy produces indented child lines compared to unindented *)
      val s2DNoIndent =
        CubeFmt.cellSetToStringWith {
          maxRows = 24, maxCols = 12, maxCellWidth = 28,
          ascii = true, showSlicer = false, showStats = false,
          indentHierarchy = false, emptyText = ""
        } cs2D
      val s2DIndent =
        CubeFmt.cellSetToStringWith {
          maxRows = 24, maxCols = 12, maxCellWidth = 28,
          ascii = true, showSlicer = false, showStats = false,
          indentHierarchy = true, emptyText = ""
        } cs2D

      (* Verify RoleSubtotal, RoleError, RoleEmpty annotations exist in Pretty.layout *)
      val doc2D = CubeFmt.cellSetToDoc {
        maxRows = 24, maxCols = 12, maxCellWidth = 28,
        ascii = false, showSlicer = true, showStats = true,
        indentHierarchy = true, emptyText = "--"
      } cs2D
      val pieces2D = Pretty.layout 10000 doc2D
      fun hasRole target =
        List.exists (fn Pretty.Begin r => r = target | _ => false) pieces2D

      (* 3D pivot with PAGES *)
      val cs3D =
        Cube.executeMdx cube
          "SELECT {[Measures].[Sales]} ON COLUMNS, {[Geo].[Geo].[Region].[Asia], [Geo].[Geo].[Region].[Americas]} ON ROWS, {[Chan].[Chan].[Channel].[Web], [Chan].[Chan].[Channel].[Retail]} ON PAGES FROM [GlobalSales]"
      val s3D = CubeFmt.cellSetToString cs3D

      (* cubeSummaryToString with scenario and role *)
      val sc = CubeWriteback.empty "FY26_Plan"
      val cubeWithMeta = Cube.withRole (SOME CubeSecurity.readOnlyAll) (Cube.withScenario (SOME sc) cube)
      val summary = CubeFmt.cubeSummaryToString cubeWithMeta

      (* toCsvString RFC 4180 (checks quoting of comma in "café, Paris" and quotes in "New \"York\"") *)
      val csvOut = CubeFmt.toCsvString cs2D
      val tsvOut = CubeFmt.toCsvStringWith CsvConfig.tsvConfig cs2D
    in
      check ("0D scalar CellSet formats Value, empty 0D cell, and empty axis",
             hasSub "Value" s0D andalso hasSub "690" s0D
             andalso hasSub "Value" s0DEmpty
             andalso hasSub "empty result" sEmptyAxis);
      check ("1D vector CellSet formats Sales, Cost, Ratio",
             hasSub "Sales" s1D andalso hasSub "Cost" s1D andalso hasSub "Ratio" s1D);
      check ("2D stacked multi-level pivot aligns all UTF-8 lines to identical DisplayWidth",
             allSameWidth
             andalso hasSub "\230\157\177\228\186\172" s2DUni
             andalso hasSub "caf\195\169, Paris" s2DUni
             andalso hasSub "Web" s2DUni
             andalso hasSub "Retail" s2DUni
             andalso hasSub "#DIV/0!" s2DUni);
      check ("Unicode vs ASCII borders",
             hasSub "\226\148\140" s2DUni andalso not (hasSub "\226\148\140" s2DAscii)
             andalso hasSub "+" s2DAscii andalso hasSub "-" s2DAscii);
      check ("maxRows/maxCols/maxCellWidth elision and showStats=false",
             hasSub "..." s2DElided
             andalso not (hasSub "molap=" s2DElided));
      check ("indentHierarchy adds 2-space level indentation on ROWS",
             hasSub "|     \230\157\177\228\186\172" s2DIndent
             andalso not (hasSub "|     \230\157\177\228\186\172" s2DNoIndent));
      check ("Pretty.doc carries semantic RoleSubtotal, RoleError, RoleEmpty, RoleNumber annotations",
             hasRole CubeFmt.RoleSubtotal
             andalso hasRole CubeFmt.RoleError
             andalso hasRole CubeFmt.RoleEmpty
             andalso hasRole CubeFmt.RoleNumber
             andalso hasRole CubeFmt.RoleBanner);
      check ("3D CellSet renders Slice 1/2 and Slice 2/2 banners",
             hasSub "Slice 1/2:" s3D andalso hasSub "Slice 2/2:" s3D);
      check ("cubeSummaryToString includes cube name, mode, role, scenario, dims, measures, cuboids",
             hasSub "GlobalSales" summary
             andalso hasSub "HOLAP" summary
             andalso hasSub "readOnlyAll" summary
             andalso hasSub "FY26_Plan" summary
             andalso hasSub "CalcMembers:" summary
             andalso hasSub "Cuboids:" summary);
      check ("toCsvString produces valid RFC 4180 quoted CSV",
             hasSub "\"caf\195\169, Paris\"" csvOut
             andalso hasSub "\"New \"\"York\"\"\"" csvOut
             andalso hasSub "value" csvOut);
      check ("toCsvStringWith supports TSV and custom CsvConfig",
             hasSub "\t" tsvOut
             andalso hasSub "caf\195\169, Paris" tsvOut
             andalso hasSub "value" tsvOut)
    end

  (* ---- 2. CubeRepl: pretty printers at depth 0 and >0, ref toggling ---- *)
  fun testCubeRepl () =
    let
      val cube = buildFmtFixture ()
      val mdx = "SELECT {[Measures].[Sales]} ON COLUMNS, {[Geo].[Geo].[Region].Members} ON ROWS FROM [GlobalSales] WHERE ([Chan].[Chan].[Channel].[Web])"
      val cs = Cube.executeMdx cube mdx
      val stmt = MdxParse.parse mdx
      val plan = Cube.planMdx cube mdx

      (* Depth 0 must return "..." *)
      val pCube0 = CubeRepl.prettyCube 0 cube
      val pCs0 = CubeRepl.prettyCellSet 0 cs
      val pStmt0 = CubeRepl.prettyStmt 0 stmt
      val pPlan0 = CubeRepl.prettyPlan 0 plan

      (* Save refs *)
      val savedAscii = !CubeRepl.ascii
      val savedSlicer = !CubeRepl.showSlicer
      val savedStats = !CubeRepl.showStats
      val savedMaxRows = !CubeRepl.maxRows
      val savedMaxCols = !CubeRepl.maxCols
      val savedMaxW = !CubeRepl.maxCellWidth
      val savedIndent = !CubeRepl.indentHierarchy

      val () = (
        CubeRepl.ascii := true;
        CubeRepl.showSlicer := true;
        CubeRepl.showStats := true
      )
      val pCube1 = CubeRepl.prettyCube 5 cube
      val pCsAscii = CubeRepl.prettyCellSet 5 cs
      val pStmt1 = CubeRepl.prettyStmt 5 stmt
      val pPlan1 = CubeRepl.prettyPlan 5 plan

      val () = (
        CubeRepl.ascii := false;
        CubeRepl.showSlicer := false;
        CubeRepl.showStats := false
      )
      val pCsUniNoBanner = CubeRepl.prettyCellSet 5 cs

      (* Restore refs *)
      val () = (
        CubeRepl.ascii := savedAscii;
        CubeRepl.showSlicer := savedSlicer;
        CubeRepl.showStats := savedStats;
        CubeRepl.maxRows := savedMaxRows;
        CubeRepl.maxCols := savedMaxCols;
        CubeRepl.maxCellWidth := savedMaxW;
        CubeRepl.indentHierarchy := savedIndent
      )
    in
      check ("Depth 0 pretty printers emit elided '...'",
             prettyContains "..." pCube0
             andalso prettyContains "..." pCs0
             andalso prettyContains "..." pStmt0
             andalso prettyContains "..." pPlan0);
      check ("Depth > 0 pretty printers emit rendered content for cube, CellSet, stmt, plan",
             prettyContains "GlobalSales" pCube1
             andalso prettyContains "+" pCsAscii
             andalso prettyContains "Where:" pCsAscii
             andalso prettyContains "molap=" pCsAscii
             andalso prettyContains "SELECT" pStmt1
             andalso prettyContains "GlobalSales" pPlan1);
      check ("Dynamic ref toggling switches Unicode/ASCII and hides slicer/stats",
             prettyContains "\226\148\140" pCsUniNoBanner
             andalso not (prettyContains "Where:" pCsUniNoBanner)
             andalso not (prettyContains "molap=" pCsUniNoBanner))
    end

  fun testAuditFmtRegressions () =
    let
      fun mkMem (id : int, nm : string, mun : string) : CubeDim.member_info = {
        id = id, dimName = "D", hierName = "H", levelName = "L", levelDepth = 1,
        name = nm, uniqueName = mun, key = CubeDim.KInt id, parent = NONE,
        unaryOp = CubeDim.OpPlus, isAll = false, isLeaf = true, properties = []
      }
      val zeroStats : CellSet.exec_stats = {
        molapHits = 0, rolapRelBatches = 0, rolapSqliteBatches = 0,
        sqliteRowsFetched = 0, calcPasses = 0, cellsEvaluated = 30,
        cellsNonEmpty = 30, pushedSqls = []
      }
      val escSlicer = mkMem (1, "Bad", "[D].[H].[\027[31mRED\nINJ]")
      val colAx : CellSet.axis = {
        axisId = MdxAst.AxisColumns, hierarchies = ["[Measures]"],
        positions = Vector.fromList [{ordinal = 0, members = [mkMem (0, "V", "[Measures].[V]")]}]
      }
      val rowAx : CellSet.axis = {
        axisId = MdxAst.AxisRows, hierarchies = ["[R]"],
        positions = Vector.fromList [{ordinal = 0, members = [mkMem (1, "R0", "[R].[R0]")]}]
      }
      (* 30 page positions > default 24 maxSlices cap to verify forward slice ordering *)
      val pageAx : CellSet.axis = {
        axisId = MdxAst.AxisPages, hierarchies = ["[P]"],
        positions = Vector.tabulate (30, fn i =>
          {ordinal = i, members = [mkMem (i, "P" ^ Int.toString i,
             if i = 0 then "[P].[P0\027[2J]" else "[P].[P" ^ Int.toString i ^ "]")]})
      }
      val cs30 = CellSet.make {
        cubeName = "Cube\027[31mBad\nName",
        slicer = [escSlicer],
        axes = Vector.fromList [colAx, rowAx, pageAx],
        cells = Vector.tabulate (30, fn i =>
          {ordinal = i, coords = [0, 0, i], value = CubeVal.VInt64 (Int64.fromInt i),
           formatted = Int.toString i, formatString = NONE, solveOrder = 0}),
        stats = zeroStats
      }
      val out30 = CubeFmt.cellSetToString cs30

      (* Negative options clamping & negative AxisNum ASCII '-' *)
      val negOut = CubeFmt.cellSetToStringWith {
        maxRows = ~5, maxCols = ~3, maxCellWidth = ~10,
        ascii = true, showSlicer = true, showStats = true,
        indentHierarchy = true, emptyText = ""
      } cs30
      val negAxCs = CellSet.make {
        cubeName = "NegAx", slicer = [],
        axes = Vector.fromList [
          colAx, rowAx,
          {axisId = MdxAst.AxisNum ~1, hierarchies = ["[P]"],
           positions = Vector.fromList [{ordinal = 0, members = [mkMem (0, "P0", "[P].[P0]")]}]}
        ],
        cells = Vector.fromList [{ordinal = 0, coords = [0, 0, 0], value = CubeVal.VInt64 1,
                                  formatted = "1", formatString = NONE, solveOrder = 0}],
        stats = zeroStats
      }
      val negAxStr = CubeFmt.cellSetToString negAxCs
    in
      check ("slicer, stats cubeName, and 3D slice headers sanitize ANSI ESC and control characters",
             not (hasSub "\027" out30)
             andalso hasSub "\\n" out30);
      check ("3D slice cap preserves forward lexicographical order (Slice 1/30 = P0, Slice 2/30 = P1) and reports remaining count",
             hasSub "Slice 1/30: PAGES=[P].[P0" out30
             andalso hasSub "Slice 2/30: PAGES=[P].[P1]" out30
             andalso not (hasSub "Slice 1/30: PAGES=[P].[P23]" out30)
             andalso hasSub "... (6 more slices)" out30);
      check ("negative width/row/col options clamp safely and negative AxisNum uses ASCII '-'",
             String.size negOut > 0
             andalso hasSub "AXIS(-1)" negAxStr
             andalso not (hasSub "AXIS(~1)" negAxStr))
    end

  val tests =
    Test.describe "cube/fmt_repl"
      [Test.it "cubefmt-0d-1d-2d-3d-utf8-csv-summary" testCubeFmt,
       Test.it "cuberepl-pretty-printers-and-refs" testCubeRepl,
       Test.it "cubefmt-audit-sanitize-slice-order-clamping" testAuditFmtRegressions]
end

structure CubeFmtReplMain =
  Main (struct val name = "cube/fmt_repl" val tests = CubeFmtReplTest.tests end)
val () = CubeFmtReplMain.main ()
