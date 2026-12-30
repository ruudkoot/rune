(* libraries: test/unit collections rational sqlite relation cube *)
(* Black-box unit and regression tests for DRILLTHROUGH (FactRel & FactSqlite),
   CubeWriteback & UPDATE CUBE (4 allocation modes, exact Rational conservation,
   parent-child signed allocation, fork/merge/diff/toRel/commitToSqlite, rollback,
   DoS & error checks), and CubeSecurity (roles, VisualTotals, cellGrant, Perspectives). *)
structure CubeWritebackSecTest =
struct
  val check = Expect.that

  fun approx (a : real, b : real) : bool =
    Real.abs (a - b) <= 1.0E~9 * Real.max (1.0, Real.max (Real.abs a, Real.abs b))

  fun hasSub (needle : string) (hay : string) : bool =
    String.isSubstring needle hay

  fun buildStarFixture () =
    let
      (* Geography dimension: All -> Region (East, West) -> City (NYC, BOS, SFO) *)
      val cGeoKey = RelCol.string "geo_key"
      val cRegion = RelCol.string "region"
      val cCity = RelCol.string "city"
      val geoTbl =
        Rel.fromColumns [
          RelCol.fromList cGeoKey ["NYC", "BOS", "SFO"],
          RelCol.fromList cRegion ["East", "East", "West"],
          RelCol.fromList cCity ["NYC", "BOS", "SFO"]
        ]
      val geoHier =
        CubeDim.buildBalanced {
          dimName = "Geo",
          hierName = "Geo",
          hasAll = true,
          allCaption = "All",
          levels = [
            {name = "Region", keyCol = RelCol.any cRegion, nameCol = NONE,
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

      (* Product dimension: All -> Category (Tech, Office) -> SKU (P1, P2, P3) *)
      val cProdKey = RelCol.string "prod_key"
      val cCat = RelCol.string "category"
      val prodTbl =
        Rel.fromColumns [
          RelCol.fromList cProdKey ["P1", "P2", "P3"],
          RelCol.fromList cCat ["Tech", "Tech", "Office"]
        ]
      val prodHier =
        CubeDim.buildBalanced {
          dimName = "Prod",
          hierName = "Prod",
          hasAll = true,
          allCaption = "All",
          levels = [
            {name = "Category", keyCol = RelCol.any cCat, nameCol = NONE,
             orderByCol = NONE, propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false},
            {name = "SKU", keyCol = RelCol.any cProdKey, nameCol = NONE,
             orderByCol = NONE, propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}
          ],
          table = prodTbl
        }
      val prodDim =
        CubeDim.makeDimension {
          name = "Prod",
          keyCol = RelCol.any cProdKey,
          hierarchies = [prodHier],
          sourceTable = SOME prodTbl
        }

      val cFactId = RelCol.int "fact_id"
      val cFactGeo = RelCol.string "geo_key"
      val cFactProd = RelCol.string "prod_key"
      val cAmount = RelCol.rational "amount"
      val cQty = RelCol.int64 "qty"
      val cWeight = RelCol.rational "weight"

      fun rat (n, d) = Rational.make (IntInf.fromInt n, IntInf.fromInt d)

      val factRel =
        Rel.fromColumns [
          RelCol.fromList cFactId [1, 2, 3, 4],
          RelCol.fromList cFactGeo ["NYC", "BOS", "SFO", "NYC"],
          RelCol.fromList cFactProd ["P1", "P1", "P2", "P3"],
          RelCol.fromList cAmount [rat (10, 1), rat (20, 1), rat (30, 1), rat (40, 1)],
          RelCol.fromList cQty [Int64.fromInt 1, Int64.fromInt 2, Int64.fromInt 3, Int64.fromInt 4],
          RelCol.fromList cWeight [rat (1, 1), rat (3, 1), rat (2, 1), rat (4, 1)]
        ]

      val mAmount = CubeSchema.rationalMeasure {name = "Amount", sourceCol = "amount", aggKind = CubeSchema.AggSum}
      val mQty : CubeSchema.measure_def = {
        name = "Qty",
        sourceCol = "qty",
        aggKind = CubeSchema.AggSum,
        precision = CubeSchema.PrecInt64,
        formatString = NONE,
        visible = true,
        timeDim = NONE,
        accountDim = NONE,
        nonEmptyBehavior = [],
        description = "Quantity"
      }
      val mWeight = CubeSchema.rationalMeasure {name = "Weight", sourceCol = "weight", aggKind = CubeSchema.AggSum}

      val schema : CubeSchema.cube_def = {
        name = "Sales",
        description = "Sales Cube",
        measureGroups = [{
          name = "SalesMG",
          factTable = "fact_sales",
          dimUsages = [
            CubeSchema.dimUsage {roleName = "Geo", dimName = "Geo", factKeyCol = "geo_key", dimKeyCol = "geo_key"},
            CubeSchema.dimUsage {roleName = "Prod", dimName = "Prod", factKeyCol = "prod_key", dimKeyCol = "prod_key"}
          ],
          measures = [mAmount, mQty, mWeight],
          ignoreUnrelatedDims = false
        }],
        calcMembers = [{
          uniqueName = "[Measures].[DoubleAmount]",
          formulaMdx = "[Measures].[Amount] * 2",
          solveOrder = 10,
          formatString = NONE,
          visible = true
        }],
        namedSets = [{
          name = "TopRegions",
          formulaMdx = "{[Geo].[Geo].[Region].[East], [Geo].[Geo].[Region].[West]}"
        }],
        mdxScript = NONE,
        perspectives = [{
          name = "ExecSummary",
          measures = ["Amount", "DoubleAmount"],
          dimensions = ["Geo"],
          namedSets = ["TopRegions"]
        }],
        defaultMeasure = SOME "Amount",
        defaultDialect = CubeSchema.DialectSsas
      }

      val cube =
        Cube.build {
          schema = schema,
          dimensions = [geoDim, prodDim],
          facts = [("SalesMG", Cube.FactRel factRel)]
        }
    in
      (cube, geoDim, prodDim, factRel)
    end

  (* ---- 1. DRILLTHROUGH (FactRel & FactSqlite, MAXROWS/FIRSTROWSET, denial) ---- *)
  fun testDrillthrough () =
    let
      val (cubeRel, _, _, _) = buildStarFixture ()
      (* East has NYC+P1 (10), BOS+P1 (20), NYC+P3 (40) => 3 fact rows *)
      val dtAllEast =
        Cube.drillthroughMdx cubeRel
          "DRILLTHROUGH SELECT {[Measures].[Amount]} ON COLUMNS FROM [Sales] WHERE ([Geo].[Geo].[Region].[East])"
      val dtPage =
        Cube.drillthroughMdx cubeRel
          "DRILLTHROUGH MAXROWS 1 FIRSTROWSET 1 SELECT {[Measures].[Amount]} ON COLUMNS FROM [Sales] WHERE ([Geo].[Geo].[Region].[East]) RETURN [fact_id], [amount]"

      val cs =
        Cube.executeMdx cubeRel
          "SELECT {[Measures].[Amount]} ON COLUMNS, {[Geo].[Geo].[Region].[East], [Geo].[Geo].[Region].[West]} ON ROWS FROM [Sales]"
      val dtCellEast = Cube.drillthroughCell {cellSet = cs, coords = [0, 0], maxRows = SOME 2} cubeRel
      val dtCellWest = Cube.drillthroughCell {cellSet = cs, coords = [0, 1], maxRows = NONE} cubeRel

      val noDrillRole : CubeSecurity.role = {
        name = "NoDrill",
        allowedCubes = NONE,
        allowedMeasures = NONE,
        deniedMeasures = [],
        hierarchyGrants = [],
        cellGrant = {readExpr = NONE, writeExpr = NONE},
        drillthroughAllowed = false,
        writebackAllowed = true
      }
      val cubeNoDrill = Cube.withRole (SOME noDrillRole) cubeRel

      (* FactSqlite DRILLTHROUGH *)
      val db = Sqlite.openMemory ()
      val () =
        Sqlite.exec (db,
          "CREATE TABLE fact_sales (fact_id INTEGER, geo_key TEXT, prod_key TEXT, amount REAL, qty INTEGER, weight REAL);" ^
          "INSERT INTO fact_sales VALUES (1, 'NYC', 'P1', 10.0, 1, 1.0);" ^
          "INSERT INTO fact_sales VALUES (2, 'BOS', 'P1', 20.0, 2, 3.0);" ^
          "INSERT INTO fact_sales VALUES (3, 'SFO', 'P2', 30.0, 3, 2.0);" ^
          "INSERT INTO fact_sales VALUES (4, 'NYC', 'P3', 40.0, 4, 4.0);")
      val cFactId = RelCol.int "fact_id"
      val cFactGeo = RelCol.string "geo_key"
      val cFactProd = RelCol.string "prod_key"
      val cAmt = RelCol.real "amount"
      val cQty = RelCol.int64 "qty"
      val cWt = RelCol.real "weight"

      val sqlSchema : CubeSchema.cube_def = {
        name = "SalesSql",
        description = "SQLite Sales",
        measureGroups = [{
          name = "SalesMG",
          factTable = "fact_sales",
          dimUsages = [
            CubeSchema.dimUsage {roleName = "Geo", dimName = "Geo", factKeyCol = "geo_key", dimKeyCol = "geo_key"},
            CubeSchema.dimUsage {roleName = "Prod", dimName = "Prod", factKeyCol = "prod_key", dimKeyCol = "prod_key"}
          ],
          measures = [
            CubeSchema.measure {name = "Amount", sourceCol = "amount", aggKind = CubeSchema.AggSum},
            {name = "Qty", sourceCol = "qty", aggKind = CubeSchema.AggSum, precision = CubeSchema.PrecInt64,
             formatString = NONE, visible = true, timeDim = NONE, accountDim = NONE, nonEmptyBehavior = [], description = ""}
          ],
          ignoreUnrelatedDims = false
        }],
        calcMembers = [],
        namedSets = [],
        mdxScript = NONE,
        perspectives = [],
        defaultMeasure = SOME "Amount",
        defaultDialect = CubeSchema.DialectSsas
      }
      val (_, geoDim, prodDim, _) = buildStarFixture ()
      val cubeSql =
        Cube.build {
          schema = sqlSchema,
          dimensions = [geoDim, prodDim],
          facts = [("SalesMG", Cube.FactSqlite {
            db = db,
            table = "fact_sales",
            cols = [RelCol.any cFactId, RelCol.any cFactGeo, RelCol.any cFactProd,
                    RelCol.any cAmt, RelCol.any cQty, RelCol.any cWt]
          })]
        }
      val dtSqlAll =
        Cube.drillthroughMdx cubeSql
          "DRILLTHROUGH SELECT {[Measures].[Amount]} ON COLUMNS FROM [SalesSql] WHERE ([Geo].[Geo].[Region].[East])"
      val dtSqlMax1 =
        Cube.drillthroughMdx cubeSql
          "DRILLTHROUGH MAXROWS 1 FIRSTROWSET 1 SELECT {[Measures].[Amount]} ON COLUMNS FROM [SalesSql] WHERE ([Geo].[Geo].[Region].[East])"
      val csSql =
        Cube.executeMdx cubeSql
          "SELECT {[Measures].[Amount]} ON COLUMNS, {[Geo].[Geo].[City].[SFO]} ON ROWS FROM [SalesSql]"
      val dtSqlCell = Cube.drillthroughCell {cellSet = csSql, coords = [0, 0], maxRows = NONE} cubeSql
      val cubeSqlNoDrill = Cube.withRole (SOME noDrillRole) cubeSql
    in
      check ("FactRel DRILLTHROUGH East returns 3 rows", Rel.nrows dtAllEast = 3);
      check ("FactRel DRILLTHROUGH MAXROWS 1 FIRSTROWSET 1 RETURN subset",
             Rel.nrows dtPage = 1 andalso Rel.ncols dtPage = 2
             andalso Rel.hasCol (dtPage, "fact_id") andalso Rel.hasCol (dtPage, "amount"));
      check ("FactRel drillthroughCell maxRows=2 and West=1",
             Rel.nrows dtCellEast = 2 andalso Rel.nrows dtCellWest = 1);
      Expect.raises ("FactRel drillthroughAllowed=false denies drillthroughMdx",
        fn Cube.CubeError _ => true | _ => false,
        fn () => Cube.drillthroughMdx cubeNoDrill
                   "DRILLTHROUGH SELECT {[Measures].[Amount]} ON COLUMNS FROM [Sales] WHERE ([Geo].[Geo].[City].[NYC])");
      Expect.raises ("FactRel drillthroughAllowed=false denies drillthroughCell",
        fn Cube.CubeError _ => true | _ => false,
        fn () => Cube.drillthroughCell {cellSet = cs, coords = [0, 0], maxRows = NONE} cubeNoDrill);
      check ("FactSqlite DRILLTHROUGH East returns 3 rows", Rel.nrows dtSqlAll = 3);
      check ("FactSqlite DRILLTHROUGH MAXROWS 1 FIRSTROWSET 1 returns 1 row",
             Rel.nrows dtSqlMax1 = 1);
      check ("FactSqlite drillthroughCell SFO returns 1 row",
             Rel.nrows dtSqlCell = 1
             andalso Vector.sub (Rel.getCol cFactId (Rel.materialize dtSqlCell), 0) = 3);
      Expect.raises ("FactSqlite drillthroughAllowed=false denies drillthroughMdx",
        fn Cube.CubeError _ => true | _ => false,
        fn () => Cube.drillthroughMdx cubeSqlNoDrill
                   "DRILLTHROUGH SELECT {[Measures].[Amount]} ON COLUMNS FROM [SalesSql] WHERE ([Geo].[Geo].[City].[SFO])");
      Sqlite.close db
    end

  (* ---- 2. CubeWriteback & Cube.updateCubeMdx (4 modes, Rational, PC, fork/merge/diff/SQLite) ---- *)
  fun testWritebackAndUpdateCube () =
    let
      val (cube, _, _, _) = buildStarFixture ()
      fun rat (n, d) = Rational.make (IntInf.fromInt n, IntInf.fromInt d)
      fun valAt (c, meas, geoMun, prodMun) =
        let
          val cs =
            Cube.executeMdx c
              ("SELECT {[Measures].[" ^ meas ^ "]} ON COLUMNS FROM [Sales] WHERE (" ^ geoMun ^ ", " ^ prodMun ^ ")")
        in
          CellSet.valueAt (cs, [0])
        end

      (* Direct CubeWriteback.allocate on all 4 modes with exact Rational.t *)
      val l1 : CubeWriteback.leaf_coord = ("Amount", [("Geo", 2), ("Prod", 2)])
      val l2 : CubeWriteback.leaf_coord = ("Amount", [("Geo", 3), ("Prod", 2)])
      val l3 : CubeWriteback.leaf_coord = ("Amount", [("Geo", 4), ("Prod", 3)])
      val leaves = [
        (l1, CubeVal.VRational (rat (10, 1)), SOME (CubeVal.VRational (rat (1, 1)))),
        (l2, CubeVal.VRational (rat (20, 1)), SOME (CubeVal.VRational (rat (2, 1)))),
        (l3, CubeVal.VRational (rat (30, 1)), SOME (CubeVal.VRational (rat (3, 1))))
      ]
      val sc0 = CubeWriteback.empty "base_sc"
      fun checkConservation (mode, targetQ) =
        let
          val currQ = rat (60, 1)
          val res =
            CubeWriteback.allocate {
              allocMode = mode,
              precision = CubeSchema.PrecRational,
              currentTotal = CubeVal.VRational currQ,
              targetValue = CubeVal.VRational targetQ,
              leaves = leaves,
              maxLeaves = 100
            } sc0
          val sumDeltas =
            List.foldl (fn ((_, v), acc) => CubeVal.add (acc, v))
              (CubeVal.VRational Rational.zero) (CubeWriteback.allDeltas (#scenario res))
        in
          #leavesUpdated res = 3
          andalso CubeVal.equal (#targetDelta res, CubeVal.VRational (Rational.- (targetQ, currQ)))
          andalso CubeVal.equal (#allocatedSum res, #targetDelta res)
          andalso CubeVal.equal (sumDeltas, #targetDelta res)
        end

      (* Non-terminating 100/3 under PrecRational *)
      val eqAllocOk = checkConservation (MdxAst.UseEqualAllocation, rat (100, 1))
      val eqIncOk = checkConservation (MdxAst.UseEqualIncrement, rat (100, 1))
      val wtAllocOk = checkConservation (MdxAst.UseWeightedAllocation, rat (100, 1))
      val wtIncOk = checkConservation (MdxAst.UseWeightedIncrement, rat (100, 1))

      (* PrecInt64 largest-remainder integer conservation *)
      val resInt64 =
        CubeWriteback.allocate {
          allocMode = MdxAst.UseEqualAllocation,
          precision = CubeSchema.PrecInt64,
          currentTotal = CubeVal.VInt64 (Int64.fromInt 10),
          targetValue = CubeVal.VInt64 (Int64.fromInt 20),
          leaves = [(l1, CubeVal.VInt64 (Int64.fromInt 3), NONE),
                    (l2, CubeVal.VInt64 (Int64.fromInt 3), NONE),
                    (l3, CubeVal.VInt64 (Int64.fromInt 4), NONE)],
          maxLeaves = 10
        } sc0

      (* Cube.updateCubeMdx across all 4 modes on East (NYC+P1=10, BOS+P1=20, NYC+P3=40 => total 70) *)
      (* Mode 1: USE_EQUAL_ALLOCATION: set East=100 -> 2 cities x 3 SKUs = 6 leaves, each 100/6 *)
      val (cEqAlloc, rEqAlloc) =
        Cube.updateCubeMdx cube
          "UPDATE CUBE [Sales] SET ([Measures].[Amount], [Geo].[Geo].[Region].[East]) = 100 USE_EQUAL_ALLOCATION"
      val eastAfterEqAlloc = valAt (cEqAlloc, "Amount", "[Geo].[Geo].[Region].[East]", "[Prod].[Prod].[All]")
      val nycP1AfterEqAlloc = valAt (cEqAlloc, "Amount", "[Geo].[Geo].[City].[NYC]", "[Prod].[Prod].[SKU].[P1]")

      (* Mode 2: USE_EQUAL_INCREMENT: East=70 -> 100 (+30 / 6 = +5 each) *)
      val (cEqInc, rEqInc) =
        Cube.updateCubeMdx cube
          "UPDATE CUBE [Sales] SET ([Measures].[Amount], [Geo].[Geo].[Region].[East]) = 100 USE_EQUAL_INCREMENT"
      val eastAfterEqInc = valAt (cEqInc, "Amount", "[Geo].[Geo].[Region].[East]", "[Prod].[Prod].[All]")
      val nycP1AfterEqInc = valAt (cEqInc, "Amount", "[Geo].[Geo].[City].[NYC]", "[Prod].[Prod].[SKU].[P1]")

      (* Mode 3: USE_WEIGHTED_ALLOCATION BY [Measures].[Weight] *)
      val (cWtAlloc, rWtAlloc) =
        Cube.updateCubeMdx cube
          "UPDATE CUBE [Sales] SET ([Measures].[Amount], [Geo].[Geo].[Region].[East]) = 160 USE_WEIGHTED_ALLOCATION BY [Measures].[Weight] * 1"
      val eastAfterWtAlloc = valAt (cWtAlloc, "Amount", "[Geo].[Geo].[Region].[East]", "[Prod].[Prod].[All]")

      (* Mode 4: USE_WEIGHTED_INCREMENT BY [Measures].[Weight] *)
      val (cWtInc, rWtInc) =
        Cube.updateCubeMdx cube
          "UPDATE CUBE [Sales] SET ([Measures].[Amount], [Geo].[Geo].[Region].[East]) = 150 USE_WEIGHTED_INCREMENT BY [Measures].[Weight] * 1"
      val eastAfterWtInc = valAt (cWtInc, "Amount", "[Geo].[Geo].[Region].[East]", "[Prod].[Prod].[All]")

      (* Rollback isolation, fork, merge, diff, toRel, commitToSqlite *)
      val sc1 = Option.valOf (Cube.activeScenario cEqInc)
      val scFork = CubeWriteback.fork ("branch_b", sc1)
      val cForked = Cube.withScenario (SOME scFork) cube
      val (cForked2, _) =
        Cube.updateCubeMdx cForked
          "UPDATE CUBE [Sales] SET ([Measures].[Amount], [Geo].[Geo].[City].[SFO], [Prod].[Prod].[SKU].[P2]) = 50 USE_EQUAL_ALLOCATION"
      val sc2 = Option.valOf (Cube.activeScenario cForked2)
      val sfoInBase = valAt (cube, "Amount", "[Geo].[Geo].[City].[SFO]", "[Prod].[Prod].[SKU].[P2]")
      val sfoInSc1 = valAt (cEqInc, "Amount", "[Geo].[Geo].[City].[SFO]", "[Prod].[Prod].[SKU].[P2]")
      val sfoInSc2 = valAt (cForked2, "Amount", "[Geo].[Geo].[City].[SFO]", "[Prod].[Prod].[SKU].[P2]")

      (* Merge inverse delta cancels out *)
      val resNeg =
        CubeWriteback.allocate {
          allocMode = MdxAst.UseEqualIncrement,
          precision = CubeSchema.PrecRational,
          currentTotal = CubeVal.VRational (rat (10, 1)),
          targetValue = CubeVal.VRational (rat (0, 1)),
          leaves = [(l1, CubeVal.VRational (rat (10, 1)), NONE)],
          maxLeaves = 10
        } sc0
      val resPos =
        CubeWriteback.allocate {
          allocMode = MdxAst.UseEqualIncrement,
          precision = CubeSchema.PrecRational,
          currentTotal = CubeVal.VRational (rat (0, 1)),
          targetValue = CubeVal.VRational (rat (10, 1)),
          leaves = [(l1, CubeVal.VRational (rat (0, 1)), NONE)],
          maxLeaves = 10
        } sc0
      val mergedZero = CubeWriteback.merge {name = "zero", base = #scenario resNeg, overlay = #scenario resPos}
      val diffRel = CubeWriteback.diff (sc1, sc2)
      val auditRel = CubeWriteback.toRel sc2
      val wbDb = Sqlite.openMemory ()
      val () = CubeWriteback.commitToSqlite {db = wbDb, tableName = "wb_audit", scenario = sc2}
      val sqlRows = Sqlite.query (wbDb, "SELECT scenario, measure, coords, delta_str FROM wb_audit", [])

      (* Parent-child signed allocation: GrossProfit = Revenue (+) + COGS (-) *)
      val cAcct = RelCol.string "acct"
      val cParent = RelCol.string "parent"
      val cOp = RelCol.string "op"
      val pcTbl =
        Rel.fromColumns [
          RelCol.fromOptList cAcct [SOME "GrossProfit", SOME "Revenue", SOME "COGS"],
          RelCol.fromOptList cParent [NONE, SOME "GrossProfit", SOME "GrossProfit"],
          RelCol.fromOptList cOp [SOME "+", SOME "+", SOME "-"]
        ]
      val pcHier =
        CubeDim.buildParentChild {
          dimName = "Account",
          hierName = "Account",
          hasAll = false,
          allCaption = "All",
          keyCol = RelCol.any cAcct,
          parentCol = RelCol.any cParent,
          nameCol = NONE,
          unaryOpCol = SOME cOp,
          weightCol = NONE,
          propCols = [],
          maxDepth = 16,
          table = pcTbl
        }
      val pcDim =
        CubeDim.makeDimension {
          name = "Account",
          keyCol = RelCol.any cAcct,
          hierarchies = [pcHier],
          sourceTable = SOME pcTbl
        }
      val pcFact =
        Rel.fromColumns [
          RelCol.fromList cAcct ["Revenue", "COGS"],
          RelCol.fromList (RelCol.rational "val") [rat (100, 1), rat (40, 1)]
        ]
      val pcSchema =
        CubeSchema.starCube {
          name = "PnL",
          factTable = "fact_pnl",
          dims = [CubeSchema.dimUsage {roleName = "Account", dimName = "Account", factKeyCol = "acct", dimKeyCol = "acct"}],
          measures = [CubeSchema.rationalMeasure {name = "Val", sourceCol = "val", aggKind = CubeSchema.AggSum}]
        }
      val pcCube = Cube.build {schema = pcSchema, dimensions = [pcDim], facts = [("PnL", Cube.FactRel pcFact)]}
      (* Current GrossProfit = 100 - 40 = 60. Update GrossProfit to 90 (+30) *)
      val (pcCubeAfter, pcAllocRes) =
        Cube.updateCubeMdx pcCube
          "UPDATE CUBE [PnL] SET ([Measures].[Val], [Account].[Account].[GrossProfit]) = 90 USE_EQUAL_INCREMENT"
      val gpAfter =
        CellSet.valueAt
          (Cube.executeMdx pcCubeAfter "SELECT {[Measures].[Val]} ON COLUMNS FROM [PnL] WHERE ([Account].[Account].[GrossProfit])",
           [0])

      (* Limits and error checks *)
      val lim1 = {
        maxCells = #maxCells CubeVal.defaultLimits,
        maxAxisTuples = #maxAxisTuples CubeVal.defaultLimits,
        maxRecursionDepth = #maxRecursionDepth CubeVal.defaultLimits,
        maxSetSize = #maxSetSize CubeVal.defaultLimits,
        maxCuboidBytes = #maxCuboidBytes CubeVal.defaultLimits,
        maxWritebackLeaves = 1,
        maxSchemaBytes = #maxSchemaBytes CubeVal.defaultLimits,
        maxXmlDepth = #maxXmlDepth CubeVal.defaultLimits
      }
      val cubeLim1 = Cube.withLimits lim1 cube
      val cubeRO = Cube.withRole (SOME CubeSecurity.readOnlyAll) cube
    in
      check ("Exact Rational sum conservation across all 4 CubeWriteback modes",
             eqAllocOk andalso eqIncOk andalso wtAllocOk andalso wtIncOk);
      check ("PrecInt64 largest-remainder integer sum conservation",
             CubeVal.equal (#allocatedSum resInt64, CubeVal.VInt64 (Int64.fromInt 10)));
      check ("updateCubeMdx USE_EQUAL_ALLOCATION exact 100/6 conservation",
             CubeVal.equal (eastAfterEqAlloc, CubeVal.VRational (rat (100, 1)))
             andalso CubeVal.equal (nycP1AfterEqAlloc, CubeVal.VRational (rat (100, 6)))
             andalso CubeVal.equal (#allocatedSum rEqAlloc, #targetDelta rEqAlloc));
      check ("updateCubeMdx USE_EQUAL_INCREMENT East=100, NYC+P1=15",
             CubeVal.equal (eastAfterEqInc, CubeVal.VRational (rat (100, 1)))
             andalso CubeVal.equal (nycP1AfterEqInc, CubeVal.VRational (rat (15, 1)))
             andalso CubeVal.equal (#allocatedSum rEqInc, CubeVal.VRational (rat (30, 1))));
      check ("updateCubeMdx USE_WEIGHTED_ALLOCATION BY Weight",
             CubeVal.equal (eastAfterWtAlloc, CubeVal.VRational (rat (160, 1)))
             andalso CubeVal.equal (#allocatedSum rWtAlloc, #targetDelta rWtAlloc));
      check ("updateCubeMdx USE_WEIGHTED_INCREMENT BY Weight",
             CubeVal.equal (eastAfterWtInc, CubeVal.VRational (rat (150, 1)))
             andalso CubeVal.equal (#allocatedSum rWtInc, #targetDelta rWtInc));
      check ("Fork & rollback isolation preserves base and parent scenarios",
             CubeVal.equal (sfoInBase, CubeVal.VRational (rat (30, 1)))
             andalso CubeVal.equal (sfoInSc1, CubeVal.VRational (rat (30, 1)))
             andalso CubeVal.equal (sfoInSc2, CubeVal.VRational (rat (50, 1)))
             andalso CubeWriteback.name scFork = "branch_b");
      check ("Merge cancels opposing deltas, diff and toRel and commitToSqlite work",
             CubeWriteback.deltaCount mergedZero = 0
             andalso Rel.nrows diffRel = 1
             andalso Rel.nrows auditRel = CubeWriteback.deltaCount sc2
             andalso List.length sqlRows = CubeWriteback.deltaCount sc2);
      check ("Parent-child signed allocation updates GrossProfit to 90",
             CubeVal.equal (gpAfter, CubeVal.VRational (rat (90, 1)))
             andalso #leavesUpdated pcAllocRes = 2);
      Expect.raises ("maxWritebackLeaves exceeded raises WritebackError in CubeWriteback.allocate",
        fn CubeWriteback.WritebackError _ => true | _ => false,
        fn () => CubeWriteback.allocate {
                   allocMode = MdxAst.UseEqualAllocation,
                   precision = CubeSchema.PrecRational,
                   currentTotal = CubeVal.VRational (rat (30, 1)),
                   targetValue = CubeVal.VRational (rat (60, 1)),
                   leaves = leaves,
                   maxLeaves = 2
                 } sc0);
      Expect.raises ("maxWritebackLeaves exceeded raises WritebackError in updateCubeMdx",
        fn CubeWriteback.WritebackError _ => true | _ => false,
        fn () => Cube.updateCubeMdx cubeLim1
                   "UPDATE CUBE [Sales] SET ([Measures].[Amount], [Geo].[Geo].[Region].[East]) = 100 USE_EQUAL_ALLOCATION");
      Expect.raises ("Zero total weight raises WritebackError",
        fn CubeWriteback.WritebackError _ => true | _ => false,
        fn () => CubeWriteback.allocate {
                   allocMode = MdxAst.UseWeightedAllocation,
                   precision = CubeSchema.PrecRational,
                   currentTotal = CubeVal.VRational (rat (0, 1)),
                   targetValue = CubeVal.VRational (rat (10, 1)),
                   leaves = [(l1, CubeVal.VRational (rat (0, 1)), SOME (CubeVal.VRational (rat (0, 1)))),
                             (l2, CubeVal.VRational (rat (0, 1)), SOME (CubeVal.VRational (rat (0, 1))))],
                   maxLeaves = 10
                 } sc0);
      Expect.raises ("Empty leaf list raises WritebackError",
        fn CubeWriteback.WritebackError _ => true | _ => false,
        fn () => CubeWriteback.allocate {
                   allocMode = MdxAst.UseEqualAllocation,
                   precision = CubeSchema.PrecRational,
                   currentTotal = CubeVal.VRational (rat (0, 1)),
                   targetValue = CubeVal.VRational (rat (10, 1)),
                   leaves = [],
                   maxLeaves = 10
                 } sc0);
      Expect.raises ("readOnlyAll role denies UPDATE CUBE",
        fn CubeWriteback.WritebackError _ => true | _ => false,
        fn () => Cube.updateCubeMdx cubeRO
                   "UPDATE CUBE [Sales] SET ([Measures].[Amount], [Geo].[Geo].[City].[NYC], [Prod].[Prod].[SKU].[P1]) = 99 USE_EQUAL_ALLOCATION");
      Sqlite.close wbDb
    end

  (* ---- 3. CubeSecurity (roles, VisualTotals, cellGrant, Perspectives) ---- *)
  fun testSecurityAndPerspectives () =
    let
      val (cube, geoDim, _, _) = buildStarFixture ()
      val geoH = CubeDim.defaultHierarchy geoDim
      fun rat (n, d) = Rational.make (IntInf.fromInt n, IntInf.fromInt d)

      val customRole : CubeSecurity.role = {
        name = "EastOnly",
        allowedCubes = SOME ["Sales"],
        allowedMeasures = SOME ["Amount", "Qty"],
        deniedMeasures = ["Qty"],
        hierarchyGrants = [{
          dimName = "Geo",
          hierName = "Geo",
          allowedMembers = SOME ["[Geo].[Geo].[Region].[East]"],
          deniedMembers = ["[Geo].[Geo].[City].[BOS]"],
          visualTotals = true,
          defaultMember = SOME "[Geo].[Geo].[Region].[East]"
        }],
        cellGrant = {readExpr = NONE, writeExpr = NONE},
        drillthroughAllowed = true,
        writebackAllowed = true
      }
      val nonVisualRole : CubeSecurity.role = {
        name = "EastNonVisual",
        allowedCubes = SOME ["Sales"],
        allowedMeasures = NONE,
        deniedMeasures = [],
        hierarchyGrants = [{
          dimName = "Geo",
          hierName = "Geo",
          allowedMembers = SOME ["[Geo].[Geo].[Region].[East]"],
          deniedMembers = ["[Geo].[Geo].[City].[BOS]"],
          visualTotals = false,
          defaultMember = NONE
        }],
        cellGrant = {readExpr = NONE, writeExpr = NONE},
        drillthroughAllowed = true,
        writebackAllowed = true
      }

      val nycId = #id (Option.valOf (CubeDim.memberByUniqueName (geoH, "[Geo].[Geo].[City].[NYC]")))
      val bosId = #id (Option.valOf (CubeDim.memberByUniqueName (geoH, "[Geo].[Geo].[City].[BOS]")))
      val sfoId = #id (Option.valOf (CubeDim.memberByUniqueName (geoH, "[Geo].[Geo].[City].[SFO]")))
      val visVec = CubeSecurity.visibleMembers (customRole, geoH, Vector.fromList [nycId, bosId, sfoId])

      (* VisualTotals = true: East = NYC(10+40=50) excluding BOS(20); All = 50 *)
      val cubeVT = Cube.withRole (SOME customRole) cube
      val csVT =
        Cube.executeMdx cubeVT
          "SELECT {[Measures].[Amount]} ON COLUMNS, {[Geo].[Geo].[All], [Geo].[Geo].[Region].[East]} ON ROWS FROM [Sales]"

      (* VisualTotals = false: East = NYC+BOS = 70, All = NYC+BOS+SFO = 100 *)
      val cubeNVT = Cube.withRole (SOME nonVisualRole) cube
      val csNVT =
        Cube.executeMdx cubeNVT
          "SELECT {[Measures].[Amount]} ON COLUMNS, {[Geo].[Geo].[All], [Geo].[Geo].[Region].[East]} ON ROWS FROM [Sales]"

      (* cellGrant.readExpr & cellGrant.writeExpr *)
      val cellSecRole : CubeSecurity.role = {
        name = "CellGuard",
        allowedCubes = NONE,
        allowedMeasures = NONE,
        deniedMeasures = [],
        hierarchyGrants = [],
        cellGrant = {
          readExpr = SOME (MdxParse.parseExpr "[Geo].[Geo].CurrentMember IS [Geo].[Geo].[City].[NYC]"),
          writeExpr = SOME (MdxParse.parseExpr "[Measures].[Amount] >= 40")
        },
        drillthroughAllowed = true,
        writebackAllowed = true
      }
      val cubeCellSec = Cube.withRole (SOME cellSecRole) cube
      val csCellSec =
        Cube.executeMdx cubeCellSec
          "SELECT {[Measures].[Amount]} ON COLUMNS, {[Geo].[Geo].[City].[NYC], [Geo].[Geo].[City].[BOS]} ON ROWS FROM [Sales]"
      val (cubeWriteAllowed, _) =
        Cube.updateCubeMdx cubeCellSec
          "UPDATE CUBE [Sales] SET ([Measures].[Amount], [Geo].[Geo].[City].[NYC]) = 60 USE_EQUAL_ALLOCATION"

      (* Perspectives *)
      val cubePersp = Cube.withPerspective (SOME "ExecSummary") cube
      val perspSchema = Cube.schema cubePersp
      val cubeRestored = Cube.withPerspective NONE cubePersp
    in
      check ("allowAll & readOnlyAll capability predicates",
             CubeSecurity.canAccessCube (CubeSecurity.allowAll, "AnyCube")
             andalso CubeSecurity.canAccessMeasure (CubeSecurity.allowAll, "Amount")
             andalso #drillthroughAllowed CubeSecurity.allowAll
             andalso #writebackAllowed CubeSecurity.allowAll
             andalso #drillthroughAllowed CubeSecurity.readOnlyAll
             andalso not (#writebackAllowed CubeSecurity.readOnlyAll));
      check ("canAccessCube & canAccessMeasure enforce allowed/denied lists",
             CubeSecurity.canAccessCube (customRole, "Sales")
             andalso not (CubeSecurity.canAccessCube (customRole, "Other"))
             andalso CubeSecurity.canAccessMeasure (customRole, "Amount")
             andalso not (CubeSecurity.canAccessMeasure (customRole, "Qty"))
             andalso not (CubeSecurity.canAccessMeasure (customRole, "Weight")));
      check ("isMemberAllowed & visibleMembers filter allowed/denied hierarchy members",
             CubeSecurity.isMemberAllowed (customRole, geoH, nycId)
             andalso not (CubeSecurity.isMemberAllowed (customRole, geoH, bosId))
             andalso not (CubeSecurity.isMemberAllowed (customRole, geoH, sfoId))
             andalso Vector.length visVec = 1
             andalso Vector.sub (visVec, 0) = nycId);
      check ("VisualTotals = true sums only allowed children (50) while VisualTotals = false shows database totals (100, 70)",
             CubeVal.equal (CellSet.valueAt (csVT, [0, 0]), CubeVal.VRational (rat (50, 1)))
             andalso CubeVal.equal (CellSet.valueAt (csVT, [0, 1]), CubeVal.VRational (rat (50, 1)))
             andalso CubeVal.equal (CellSet.valueAt (csNVT, [0, 0]), CubeVal.VRational (rat (100, 1)))
             andalso CubeVal.equal (CellSet.valueAt (csNVT, [0, 1]), CubeVal.VRational (rat (70, 1))));
      check ("cellGrant.readExpr allows NYC (50) and returns SecurityDenied (#N/A) for BOS",
             CubeVal.equal (CellSet.valueAt (csCellSec, [0, 0]), CubeVal.VRational (rat (50, 1)))
             andalso CubeVal.equal (CellSet.valueAt (csCellSec, [0, 1]), CubeVal.VError CubeVal.SecurityDenied)
             andalso #formatted (CellSet.cellAt (csCellSec, [0, 1])) = "#N/A");
      check ("cellGrant.writeExpr allows NYC writeback (Amount=60 >= 40)",
             CubeVal.equal (
               CellSet.valueAt (
                 Cube.executeMdx cubeWriteAllowed
                   "SELECT {[Measures].[Amount]} ON COLUMNS FROM [Sales] WHERE ([Geo].[Geo].[City].[NYC])",
                 [0]),
               CubeVal.VRational (rat (60, 1))));
      Expect.raises ("cellGrant.writeExpr denies BOS writeback (Amount=20 < 40)",
        fn CubeWriteback.WritebackError _ => true | _ => false,
        fn () => Cube.updateCubeMdx cubeCellSec
                   "UPDATE CUBE [Sales] SET ([Measures].[Amount], [Geo].[Geo].[City].[BOS]) = 99 USE_EQUAL_ALLOCATION");
      check ("Perspectives filter measures, dimensions, calcMembers, namedSets and restore cleanly",
             List.map #name (CubeSchema.allMeasures perspSchema) = ["Amount"]
             andalso CubeSchema.allDimRoles perspSchema = ["Geo"]
             andalso List.length (#calcMembers perspSchema) = 1
             andalso List.length (#namedSets perspSchema) = 1
             andalso List.length (CubeSchema.allMeasures (Cube.schema cubeRestored)) = 3
             andalso List.length (CubeSchema.allDimRoles (Cube.schema cubeRestored)) = 2);
      Expect.raises ("Unknown perspective raises CubeError",
        fn Cube.CubeError _ => true | _ => false,
        fn () => Cube.withPerspective (SOME "NoSuchPerspective") cube)
    end

  (* ---- 4. Audit Regressions: Security, Drillthrough, Writeback, Navigation ---- *)
  fun testAuditSecurityAndWritebackRegressions () =
    let
      val (cube, geoDim, _, _) = buildStarFixture ()
      val geoH = CubeDim.defaultHierarchy geoDim
      fun rat (n, d) = Rational.make (IntInf.fromInt n, IntInf.fromInt d)
      val allId = #id (Option.valOf (CubeDim.memberByUniqueName (geoH, "[Geo].[Geo].[All]")))
      val eastId = #id (Option.valOf (CubeDim.memberByUniqueName (geoH, "[Geo].[Geo].[Region].[East]")))
      val nycId = #id (Option.valOf (CubeDim.memberByUniqueName (geoH, "[Geo].[Geo].[City].[NYC]")))
      val bosId = #id (Option.valOf (CubeDim.memberByUniqueName (geoH, "[Geo].[Geo].[City].[BOS]")))
      val sfoId = #id (Option.valOf (CubeDim.memberByUniqueName (geoH, "[Geo].[Geo].[City].[SFO]")))

      val eastNoBosVT : CubeSecurity.role = {
        name = "EastNoBosVT",
        allowedCubes = SOME ["Sales"],
        allowedMeasures = SOME ["Amount"],
        deniedMeasures = [],
        hierarchyGrants = [{
          dimName = "Geo",
          hierName = "Geo",
          allowedMembers = SOME ["[Geo].[Geo].[Region].[East]"],
          deniedMembers = ["[Geo].[Geo].[City].[BOS]"],
          visualTotals = true,
          defaultMember = NONE
        }],
        cellGrant = {readExpr = NONE, writeExpr = NONE},
        drillthroughAllowed = true,
        writebackAllowed = true
      }
      val eastNoBosNVT : CubeSecurity.role = {
        name = "EastNoBosNVT",
        allowedCubes = SOME ["Sales"],
        allowedMeasures = SOME ["Amount"],
        deniedMeasures = [],
        hierarchyGrants = [{
          dimName = "Geo",
          hierName = "Geo",
          allowedMembers = SOME ["[Geo].[Geo].[Region].[East]"],
          deniedMembers = ["[Geo].[Geo].[City].[BOS]"],
          visualTotals = false,
          defaultMember = NONE
        }],
        cellGrant = {readExpr = NONE, writeExpr = NONE},
        drillthroughAllowed = true,
        writebackAllowed = true
      }
      val cubeVT = Cube.withRole (SOME eastNoBosVT) cube
      val cubeNVT = Cube.withRole (SOME eastNoBosNVT) cube

      (* Direct MUN reference in formula, navigation (.NextMember), and .Properties on denied member BOS *)
      val csLeakFormula =
        Cube.executeMdx cubeNVT
          "WITH MEMBER [Measures].[LeakBos] AS ([Measures].[Amount], [Geo].[Geo].[City].[BOS]) SELECT {[Measures].[LeakBos]} ON COLUMNS FROM [Sales]"
      val csNextOfNyc =
        Cube.executeMdx cubeNVT
          "WITH MEMBER [Measures].[NextName] AS [Geo].[Geo].[City].[NYC].NextMember.Name SELECT {[Measures].[NextName]} ON COLUMNS FROM [Sales]"
      val csBosProp =
        Cube.executeMdx cubeNVT
          "WITH MEMBER [Measures].[BosProp] AS [Geo].[Geo].[City].[BOS].Properties(\"Name\") SELECT {[Measures].[BosProp]} ON COLUMNS FROM [Sales]"
      val csDeniedCalc =
        Cube.executeMdx cubeVT
          "WITH MEMBER [Measures].[ProbeCalc] AS [Measures].[DoubleAmount] SELECT {[Measures].[ProbeCalc]} ON COLUMNS FROM [Sales]"

      (* Denying cube's defaultMeasure (Amount) must fall back to visible measure Qty *)
      val qtyOnlyRole : CubeSecurity.role = {
        name = "QtyOnly",
        allowedCubes = SOME ["Sales"],
        allowedMeasures = SOME ["Qty"],
        deniedMeasures = [],
        hierarchyGrants = [],
        cellGrant = {readExpr = NONE, writeExpr = NONE},
        drillthroughAllowed = true,
        writebackAllowed = false
      }
      val cubeQtyOnly = Cube.withRole (SOME qtyOnlyRole) cube
      val csDefaultFallback =
        Cube.executeMdx cubeQtyOnly "SELECT {[Geo].[Geo].[All]} ON COLUMNS FROM [Sales]"
      val csDefaultMeasName =
        Cube.executeMdx cubeQtyOnly
          "WITH MEMBER [Measures].[DefM] AS [Measures].DefaultMember.Name SELECT {[Measures].[DefM]} ON COLUMNS FROM [Sales]"

      (* cellGrant.readExpr cannot be bypassed by constant WITH MEMBER *)
      val cellSecRole : CubeSecurity.role = {
        name = "CellGuard",
        allowedCubes = NONE,
        allowedMeasures = NONE,
        deniedMeasures = [],
        hierarchyGrants = [],
        cellGrant = {
          readExpr = SOME (MdxParse.parseExpr "[Geo].[Geo].CurrentMember IS [Geo].[Geo].[City].[NYC]"),
          writeExpr = NONE
        },
        drillthroughAllowed = true,
        writebackAllowed = true
      }
      val cubeCellSec = Cube.withRole (SOME cellSecRole) cube
      val csConstBypass =
        Cube.executeMdx cubeCellSec
          "WITH MEMBER [Measures].[ConstLeak] AS 999 SELECT {[Measures].[ConstLeak]} ON COLUMNS, {[Geo].[Geo].[City].[NYC], [Geo].[Geo].[City].[BOS]} ON ROWS FROM [Sales]"

      (* DRILLTHROUGH under role security must filter denied cities BOS & SFO *)
      val dtVTEast =
        Cube.drillthroughMdx cubeVT
          "DRILLTHROUGH SELECT {[Measures].[Amount]} ON COLUMNS FROM [Sales] WHERE ([Geo].[Geo].[Region].[East])"
      val dtNVTAll =
        Cube.drillthroughMdx cubeNVT
          "DRILLTHROUGH SELECT {[Measures].[Amount]} ON COLUMNS FROM [Sales] WHERE ([Geo].[Geo].[All])"
      val dtVTEastGeos = Rel.getCol (RelCol.string "geo_key") (Rel.materialize dtVTEast)
      val dtNVTAllGeos = Rel.getCol (RelCol.string "geo_key") (Rel.materialize dtNVTAll)

      (* CubeSecurity fail-closed grants, multi-grant intersection, unbracketed & escaped MUNs *)
      val unresolvedAllowRole : CubeSecurity.role = {
        name = "UnresolvedAllow",
        allowedCubes = NONE,
        allowedMeasures = NONE,
        deniedMeasures = [],
        hierarchyGrants = [{
          dimName = "Geo",
          hierName = "Geo",
          allowedMembers = SOME ["[Geo].[Geo].[City].[NoSuchCity]"],
          deniedMembers = [],
          visualTotals = true,
          defaultMember = NONE
        }],
        cellGrant = {readExpr = NONE, writeExpr = NONE},
        drillthroughAllowed = false,
        writebackAllowed = false
      }
      val fullyDeniedAllowRole : CubeSecurity.role = {
        name = "FullyDenied",
        allowedCubes = NONE,
        allowedMeasures = NONE,
        deniedMeasures = [],
        hierarchyGrants = [{
          dimName = "Geo",
          hierName = "Geo",
          allowedMembers = SOME ["[Geo].[Geo].[Region].[East]"],
          deniedMembers = ["[Geo].[Geo].[Region].[East]"],
          visualTotals = true,
          defaultMember = NONE
        }],
        cellGrant = {readExpr = NONE, writeExpr = NONE},
        drillthroughAllowed = false,
        writebackAllowed = false
      }
      val multiGrantRole : CubeSecurity.role = {
        name = "MultiGrant",
        allowedCubes = NONE,
        allowedMeasures = NONE,
        deniedMeasures = ["Measures.Qty", "[Measures].[Price [USD]]]"],
        hierarchyGrants = [
          {dimName = "Geo", hierName = "Geo",
           allowedMembers = SOME ["[Geo].[Geo].[Region].[East]"], deniedMembers = [],
           visualTotals = false, defaultMember = NONE},
          {dimName = "Geo", hierName = "Geo",
           allowedMembers = NONE, deniedMembers = ["[Geo].[Geo].[City].[BOS]"],
           visualTotals = true, defaultMember = NONE}
        ],
        cellGrant = {readExpr = NONE, writeExpr = NONE},
        drillthroughAllowed = false,
        writebackAllowed = false
      }

      (* Cube.drillDown under role must not expose denied child BOS *)
      val csEast =
        Cube.executeMdx cubeVT
          "SELECT {[Measures].[Amount]} ON COLUMNS, {[Geo].[Geo].[Region].[East]} ON ROWS FROM [Sales]"
      val csEastDrilled =
        Cube.drillDown {cellSet = csEast, axis = MdxAst.AxisRows, memberMun = "[Geo].[Geo].[Region].[East]"} cubeVT
      val drilledRowPos = #positions (CellSet.axisAt (csEastDrilled, 1))
      val drilledNames =
        List.tabulate (Vector.length drilledRowPos, fn i =>
          case #members (Vector.sub (drilledRowPos, i)) of
            m :: _ => #name m
          | [] => "")

      (* UPDATE CUBE on wrong cube / denied measure / denied member must fail *)
      val otherCubeRole : CubeSecurity.role = {
        name = "OtherCubeOnly",
        allowedCubes = SOME ["OtherCube"],
        allowedMeasures = NONE,
        deniedMeasures = [],
        hierarchyGrants = [],
        cellGrant = {readExpr = NONE, writeExpr = NONE},
        drillthroughAllowed = false,
        writebackAllowed = true
      }
      val cubeOtherOnly = Cube.withRole (SOME otherCubeRole) cube

      (* 2-dim ParentChild P&L cube with non-alphabetical dimUsages [Period, Account] *)
      val cPer = RelCol.string "period"
      val perTbl = Rel.fromColumns [RelCol.fromList cPer ["2026"]]
      val perHier =
        CubeDim.buildBalanced {
          dimName = "Period",
          hierName = "Period",
          hasAll = true,
          allCaption = "All",
          levels = [{name = "Year", keyCol = RelCol.any cPer, nameCol = NONE,
                     orderByCol = NONE, propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}],
          table = perTbl
        }
      val perDim =
        CubeDim.makeDimension {
          name = "Period",
          keyCol = RelCol.any cPer,
          hierarchies = [perHier],
          sourceTable = SOME perTbl
        }
      val cAcct = RelCol.string "acct"
      val cParent = RelCol.string "parent"
      val cOp = RelCol.string "op"
      val pcTbl =
        Rel.fromColumns [
          RelCol.fromOptList cAcct [SOME "GrossProfit", SOME "Revenue", SOME "COGS"],
          RelCol.fromOptList cParent [NONE, SOME "GrossProfit", SOME "GrossProfit"],
          RelCol.fromOptList cOp [SOME "+", SOME "+", SOME "-"]
        ]
      val pcHier =
        CubeDim.buildParentChild {
          dimName = "Account",
          hierName = "Account",
          hasAll = false,
          allCaption = "All",
          keyCol = RelCol.any cAcct,
          parentCol = RelCol.any cParent,
          nameCol = NONE,
          unaryOpCol = SOME cOp,
          weightCol = NONE,
          propCols = [],
          maxDepth = 16,
          table = pcTbl
        }
      val pcDim =
        CubeDim.makeDimension {
          name = "Account",
          keyCol = RelCol.any cAcct,
          hierarchies = [pcHier],
          sourceTable = SOME pcTbl
        }
      val pcFact2 =
        Rel.fromColumns [
          RelCol.fromList cPer ["2026", "2026"],
          RelCol.fromList cAcct ["Revenue", "COGS"],
          RelCol.fromList (RelCol.rational "val") [rat (100, 1), rat (40, 1)]
        ]
      val pcSchema2 =
        CubeSchema.starCube {
          name = "PnL2",
          factTable = "fact_pnl2",
          dims = [
            CubeSchema.dimUsage {roleName = "Period", dimName = "Period", factKeyCol = "period", dimKeyCol = "period"},
            CubeSchema.dimUsage {roleName = "Account", dimName = "Account", factKeyCol = "acct", dimKeyCol = "acct"}
          ],
          measures = [CubeSchema.rationalMeasure {name = "Val", sourceCol = "val", aggKind = CubeSchema.AggSum}]
        }
      val pcCube2 =
        Cube.build {
          schema = pcSchema2,
          dimensions = [perDim, pcDim],
          facts = [("PnL2", Cube.FactRel pcFact2)]
        }
      val (pcCube2After, _) =
        Cube.updateCubeMdx pcCube2
          "UPDATE CUBE [PnL2] SET ([Measures].[Val], [Period].[Period].[Year].[2026], [Account].[Account].[GrossProfit]) = 90 USE_EQUAL_INCREMENT"
      val gp2After =
        CellSet.valueAt
          (Cube.executeMdx pcCube2After
             "SELECT {[Measures].[Val]} ON COLUMNS FROM [PnL2] WHERE ([Period].[Period].[Year].[2026], [Account].[Account].[GrossProfit])",
           [0])
    in
      Expect.raises ("Direct axis reference to denied member BOS raises CubeError",
        fn Cube.CubeError _ => true | _ => false,
        fn () => Cube.executeMdx cubeNVT
                   "SELECT {[Measures].[Amount]} ON COLUMNS, {[Geo].[Geo].[City].[BOS]} ON ROWS FROM [Sales]");
      check ("Denied member in formula, .NextMember, .Properties, and denied schema calc measure do not leak",
             CubeVal.equal (CellSet.valueAt (csLeakFormula, [0]), CubeVal.VError CubeVal.SecurityDenied)
             andalso CubeVal.equal (CellSet.valueAt (csNextOfNyc, [0]), CubeVal.VString "")
             andalso CubeVal.equal (CellSet.valueAt (csBosProp, [0]), CubeVal.VError CubeVal.SecurityDenied)
             andalso CubeVal.equal (CellSet.valueAt (csDeniedCalc, [0]), CubeVal.VError CubeVal.SecurityDenied));
      check ("Denying cube defaultMeasure falls back to visible measure Qty",
             CubeVal.equal (CellSet.valueAt (csDefaultFallback, [0]), CubeVal.VInt64 (Int64.fromInt 10))
             andalso CubeVal.equal (CellSet.valueAt (csDefaultMeasName, [0]), CubeVal.VString "Qty"));
      check ("cellGrant.readExpr blocks constant WITH MEMBER bypass at BOS while allowing NYC",
             CubeVal.equal (CellSet.valueAt (csConstBypass, [0, 0]), CubeVal.VInt64 (Int64.fromInt 999))
             andalso CubeVal.equal (CellSet.valueAt (csConstBypass, [0, 1]), CubeVal.VError CubeVal.SecurityDenied));
      check ("DRILLTHROUGH enforces hierarchyGrants and hides denied BOS/SFO rows under both VT and NVT",
             Vector.length dtVTEastGeos = 2
             andalso Vector.all (fn g => g = "NYC") dtVTEastGeos
             andalso Vector.length dtNVTAllGeos = 2
             andalso Vector.all (fn g => g = "NYC") dtNVTAllGeos);
      Expect.raises ("DRILLTHROUGH on denied measure raises CubeError",
        fn Cube.CubeError _ => true | _ => false,
        fn () => Cube.drillthroughMdx cubeVT
                   "DRILLTHROUGH SELECT {[Measures].[Qty]} ON COLUMNS FROM [Sales] WHERE ([Geo].[Geo].[City].[NYC])");
      Expect.raises ("DRILLTHROUGH on denied member raises CubeError",
        fn Cube.CubeError _ => true | _ => false,
        fn () => Cube.drillthroughMdx cubeVT
                   "DRILLTHROUGH SELECT {[Measures].[Amount]} ON COLUMNS FROM [Sales] WHERE ([Geo].[Geo].[City].[BOS])");
      Expect.raises ("DRILLTHROUGH on cell denied by cellGrant.readExpr raises CubeError",
        fn Cube.CubeError _ => true | _ => false,
        fn () => Cube.drillthroughMdx cubeCellSec
                   "DRILLTHROUGH SELECT {[Measures].[Amount]} ON COLUMNS FROM [Sales] WHERE ([Geo].[Geo].[City].[BOS])");
      check ("Unresolved or fully-denied allowedMembers denies [All] fail-closed",
             not (CubeSecurity.isMemberAllowed (unresolvedAllowRole, geoH, allId))
             andalso not (CubeSecurity.isMemberAllowed (unresolvedAllowRole, geoH, nycId))
             andalso not (CubeSecurity.isMemberAllowed (fullyDeniedAllowRole, geoH, allId))
             andalso not (CubeSecurity.isMemberAllowed (fullyDeniedAllowRole, geoH, eastId))
             andalso not (CubeSecurity.isMemberAllowed (fullyDeniedAllowRole, geoH, nycId)));
      check ("Multiple hierarchyGrants intersect fail-closed and unbracketed/escaped deniedMeasures match",
             CubeSecurity.isMemberAllowed (multiGrantRole, geoH, nycId)
             andalso not (CubeSecurity.isMemberAllowed (multiGrantRole, geoH, bosId))
             andalso not (CubeSecurity.isMemberAllowed (multiGrantRole, geoH, sfoId))
             andalso not (CubeSecurity.canAccessMeasure (multiGrantRole, "Qty"))
             andalso not (CubeSecurity.canAccessMeasure (multiGrantRole, "Price [USD]"))
             andalso CubeSecurity.canAccessMeasure (multiGrantRole, "Amount"));
      check ("Cube.drillDown under role exposes only permitted NYC child, not BOS",
             drilledNames = ["East", "NYC"]);
      Expect.raises ("UPDATE CUBE on denied measure raises WritebackError",
        fn CubeWriteback.WritebackError _ => true | _ => false,
        fn () => Cube.updateCubeMdx cubeVT
                   "UPDATE CUBE [Sales] SET ([Measures].[Qty], [Geo].[Geo].[City].[NYC]) = 10 USE_EQUAL_ALLOCATION");
      Expect.raises ("UPDATE CUBE on denied cube raises WritebackError",
        fn CubeWriteback.WritebackError _ => true | _ => false,
        fn () => Cube.updateCubeMdx cubeOtherOnly
                   "UPDATE CUBE [Sales] SET ([Measures].[Amount], [Geo].[Geo].[City].[NYC]) = 50 USE_EQUAL_ALLOCATION");
      Expect.raises ("UPDATE CUBE on denied member BOS raises WritebackError",
        fn CubeWriteback.WritebackError _ => true | _ => false,
        fn () => Cube.updateCubeMdx cubeNVT
                   "UPDATE CUBE [Sales] SET ([Measures].[Amount], [Geo].[Geo].[City].[BOS]) = 50 USE_EQUAL_ALLOCATION");
      check ("2-dim ParentChild writeback with non-alphabetical dimUsages conserves exact GrossProfit = 90",
             CubeVal.equal (gp2After, CubeVal.VRational (rat (90, 1))));
      Expect.raises ("CubeWriteback.allocate rejects duplicate leaf_coords (even in different dim order)",
        fn CubeWriteback.WritebackError _ => true | _ => false,
        fn () => CubeWriteback.allocate {
                   allocMode = MdxAst.UseEqualAllocation,
                   precision = CubeSchema.PrecRational,
                   currentTotal = CubeVal.VRational (rat (20, 1)),
                   targetValue = CubeVal.VRational (rat (40, 1)),
                   leaves = [
                     (("Amount", [("Geo", 1), ("Prod", 2)]), CubeVal.VRational (rat (10, 1)), NONE),
                     (("Amount", [("Prod", 2), ("Geo", 1)]), CubeVal.VRational (rat (10, 1)), NONE)
                   ],
                   maxLeaves = 10
                 } (CubeWriteback.empty "dup"))
    end

  val tests =
    Test.describe "cube/writeback_sec"
      [Test.it "drillthrough-rel-and-sqlite" testDrillthrough,
       Test.it "writeback-4-modes-rational-pc-scenarios" testWritebackAndUpdateCube,
       Test.it "security-visualtotals-cellgrant-perspectives" testSecurityAndPerspectives,
       Test.it "audit-security-writeback-regressions" testAuditSecurityAndWritebackRegressions]
end

structure CubeWritebackSecMain =
  Main (struct val name = "cube/writeback_sec" val tests = CubeWritebackSecTest.tests end)
val () = CubeWritebackSecMain.main ()
