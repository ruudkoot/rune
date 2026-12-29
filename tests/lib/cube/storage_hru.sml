(* libraries: test/unit collections calendar rational sqlite relation cube *)
(* Black-box unit tests for tri-mode equivalence (ModeRolap = ModeMolap = ModeHolap)
   across star, snowflake, SQLite pushdown, virtual multi-cube, semi-additive, and
   parent-child unary operators; DenseTile vs SparseCsr parity; adviseHru & budgetBytes;
   covers / findBestCovering; CubeStore.toBackendSource via Rel.fromBackend; and
   Cube.applyDelta (RelIvm) == Cube.refresh. *)
structure CubeStorageHruTest =
struct
  val check = Expect.that

  fun approx (a : real, b : real) : bool =
    Real.abs (a - b) <= 1.0E~6 * Real.max (1.0, Real.max (Real.abs a, Real.abs b))

  fun cellApprox (v : CubeVal.cell_val, expected : real) : bool =
    case CubeVal.toRealOpt v of
      SOME r => approx (r, expected)
    | NONE => false

  fun vecToList v = Vector.foldr (op ::) [] v

  fun rat (n : int, d : int) : Rational.t =
    Rational.make (IntInf.fromInt n, IntInf.fromInt d)

  fun ymd (y, m, d) = CivilDate.fromYmd {year = y, month = m, day = d}

  fun cellSetsEqual (csA : CellSet.t, csB : CellSet.t) : bool =
    let
      val n = CellSet.cellCount csA
      fun go i =
        if i >= n then true
        else
          let
            val va = #value (CellSet.cellByOrdinal (csA, i))
            val vb = #value (CellSet.cellByOrdinal (csB, i))
          in
            (CubeVal.equal (va, vb) orelse
             (case (CubeVal.toRealOpt va, CubeVal.toRealOpt vb) of
                (SOME ra, SOME rb) => approx (ra, rb)
              | _ => false))
            andalso go (i + 1)
          end
    in
      CellSet.axisCount csA = CellSet.axisCount csB
      andalso n = CellSet.cellCount csB
      andalso go 0
    end

  fun assertTriModeEqual (label : string, cBase : Cube.t, mdx : string) : CellSet.t =
    let
      val cRolap = Cube.withMode CubeStore.ModeRolap cBase
      val cMolap = Cube.withMode CubeStore.ModeMolap cBase
      val cHolap = Cube.withMode CubeStore.ModeHolap cBase
      val csR = Cube.executeMdx cRolap mdx
      val csM = Cube.executeMdx cMolap mdx
      val csH = Cube.executeMdx cHolap mdx
    in
      check (label ^ " (ROLAP = MOLAP = HOLAP)",
             cellSetsEqual (csR, csM) andalso cellSetsEqual (csR, csH));
      csH
    end

  fun testTriModeStarSnowflakeAndVirtual () =
    let
      val (timeDim, _) = CubeDim.buildTimeDimension {
        dimName = "Date", hierName = "Calendar",
        system = CalendarSystem.Gregorian,
        grains = [CalendarSystem.GrainYear, CalendarSystem.GrainMonth, CalendarSystem.GrainDay],
        range = DateRange.closed (ymd (2026, 1, 1), ymd (2026, 2, 28)),
        locale = NONE, hasAll = true
      }

      (* Snowflake Geo: dim_country -> dim_city *)
      val cCid = RelCol.int "country_id"
      val cCName = RelCol.string "country"
      val cCityId = RelCol.int "city_id"
      val cCityName = RelCol.string "city"

      val dimCountry = Rel.fromColumns [
        RelCol.fromList cCid [1, 2],
        RelCol.fromList cCName ["USA", "Canada"]
      ]
      val dimCity = Rel.fromColumns [
        RelCol.fromList cCityId [10, 11, 20],
        RelCol.fromList cCityName ["NYC", "LA", "TOR"],
        RelCol.fromList cCid [1, 1, 2]
      ]
      val geoJoined = Rel.equijoin [RelCol.any cCid] (dimCity, dimCountry)
      val hGeo = CubeDim.buildBalanced {
        dimName = "Geo", hierName = "Geo", hasAll = true, allCaption = "All",
        levels = [
          {name = "Country", keyCol = RelCol.any cCName, nameCol = NONE, orderByCol = NONE,
           propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false},
          {name = "City", keyCol = RelCol.any cCityId, nameCol = SOME (RelCol.any cCityName), orderByCol = NONE,
           propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}
        ],
        table = geoJoined
      }
      val geoDim = CubeDim.makeDimension {
        name = "Geo", keyCol = RelCol.any cCityId, hierarchies = [hGeo], sourceTable = SOME geoJoined
      }

      val fDate = RelCol.date "date"
      val fCity = RelCol.int "city_id"
      val fSales = RelCol.real "sales"
      val fExact = RelCol.rational "exact_amt"
      val fCust = RelCol.int64 "cust_id"
      val fBudget = RelCol.real "budget"

      val fSalesRel = Rel.fromColumns [
        RelCol.fromList fDate [ymd (2026, 1, 5), ymd (2026, 1, 10), ymd (2026, 1, 15), ymd (2026, 2, 10)],
        RelCol.fromList fCity [10, 10, 11, 20],
        RelCol.fromList fSales [100.0, 200.0, 300.0, 400.0],
        RelCol.fromList fExact [rat (1, 3), rat (2, 3), rat (5, 2), rat (7, 4)],
        RelCol.fromList fCust [Int64.fromInt 1001, Int64.fromInt 1001, Int64.fromInt 1002, Int64.fromInt 1003]
      ]
      val fBudgetRel = Rel.fromColumns [
        RelCol.fromList fDate [ymd (2026, 1, 5), ymd (2026, 2, 10)],
        RelCol.fromList fCity [10, 20],
        RelCol.fromList fBudget [500.0, 450.0]
      ]

      val geoUsageSnowflake : CubeSchema.dim_usage = {
        roleName = "Geo",
        dimName = "Geo",
        factKeyCol = "city_id",
        dimKeyCol = "city_id",
        snowflake = [{tableName = "dim_country", leftKey = "country_id", rightKey = "country_id"}],
        degenerate = false
      }
      val dateUsage = CubeSchema.dimUsage {roleName = "Date", dimName = "Date", factKeyCol = "date", dimKeyCol = "date"}

      val starSchema = CubeSchema.starCube {
        name = "StarSnow",
        factTable = "fact_sales",
        dims = [dateUsage, geoUsageSnowflake],
        measures = [
          CubeSchema.measure {name = "Sales", sourceCol = "sales", aggKind = CubeSchema.AggSum},
          CubeSchema.rationalMeasure {name = "ExactAmt", sourceCol = "exact_amt", aggKind = CubeSchema.AggSum},
          CubeSchema.measure {name = "AvgSale", sourceCol = "sales", aggKind = CubeSchema.AggAvg},
          CubeSchema.measure {name = "MinSale", sourceCol = "sales", aggKind = CubeSchema.AggMin},
          CubeSchema.measure {name = "MaxSale", sourceCol = "sales", aggKind = CubeSchema.AggMax},
          CubeSchema.measure {name = "RowCnt", sourceCol = "", aggKind = CubeSchema.AggCount},
          CubeSchema.measure {name = "CustCnt", sourceCol = "cust_id", aggKind = CubeSchema.AggDistinctCount}
        ]
      }
      val starCube =
        Cube.buildWithOptions {
          mode = CubeStore.ModeHolap,
          dialect = CubeSchema.DialectSsas,
          limits = CubeVal.defaultLimits,
          autoAdviseCuboids = true,
          maxAutoCuboids = 4,
          denseThreshold = 0.25
        } {
          schema = starSchema,
          dimensions = [timeDim, geoDim],
          facts = [("StarSnow", Cube.FactRel fSalesRel)]
        }

      val csStar =
        assertTriModeEqual ("star/snowflake all aggs", starCube,
          "SELECT {[Measures].[Sales], [Measures].[ExactAmt], [Measures].[AvgSale], [Measures].[MinSale], [Measures].[MaxSale], [Measures].[RowCnt], [Measures].[CustCnt]} ON COLUMNS, {[Geo].[Geo].[All], [Geo].[Geo].[USA], [Geo].[Geo].[USA].[NYC], [Geo].[Geo].[Canada]} ON ROWS FROM [StarSnow]")

      (* Virtual multi-cube *)
      val virtSchema = CubeSchema.virtualCube {
        name = "VirtMulti",
        measureGroups = [
          {name = "SalesMG", factTable = "fact_sales", dimUsages = [dateUsage, geoUsageSnowflake],
           measures = [CubeSchema.measure {name = "Sales", sourceCol = "sales", aggKind = CubeSchema.AggSum}],
           ignoreUnrelatedDims = false},
          {name = "BudgetMG", factTable = "fact_budget", dimUsages = [dateUsage, geoUsageSnowflake],
           measures = [CubeSchema.measure {name = "Budget", sourceCol = "budget", aggKind = CubeSchema.AggSum}],
           ignoreUnrelatedDims = false}
        ],
        calcMembers = [{
          uniqueName = "[Measures].[Variance]",
          formulaMdx = "[Measures].[Sales] - [Measures].[Budget]",
          solveOrder = 1, formatString = NONE, visible = true
        }],
        namedSets = []
      }
      val virtCube =
        Cube.buildWithOptions {
          mode = CubeStore.ModeHolap,
          dialect = CubeSchema.DialectSsas,
          limits = CubeVal.defaultLimits,
          autoAdviseCuboids = true,
          maxAutoCuboids = 4,
          denseThreshold = 0.25
        } {
          schema = virtSchema,
          dimensions = [timeDim, geoDim],
          facts = [("SalesMG", Cube.FactRel fSalesRel), ("BudgetMG", Cube.FactRel fBudgetRel)]
        }
      val csVirt =
        assertTriModeEqual ("virtual multi-cube", virtCube,
          "SELECT {[Measures].[Sales], [Measures].[Budget], [Measures].[Variance]} ON COLUMNS, {[Geo].[Geo].[All], [Geo].[Geo].[USA].[NYC], [Geo].[Geo].[Canada].[TOR]} ON ROWS FROM [VirtMulti]")
    in
      check ("star/snowflake exact Rational sum & distinct count values",
             CubeVal.equal (CellSet.valueAt (csStar, [1, 0]), CubeVal.VRational (rat (21, 4)))
             andalso cellApprox (CellSet.valueAt (csStar, [2, 1]), 200.0)
             andalso cellApprox (CellSet.valueAt (csStar, [6, 1]), 2.0)
             andalso cellApprox (CellSet.valueAt (csVirt, [2, 0]), 50.0))
    end

  fun testTriModeSqlitePushdown () =
    let
      val db = Sqlite.openMemory ()
      val () = Sqlite.exec (db, "CREATE TABLE fact_sql (reg_id INTEGER, prod_id INTEGER, rev REAL, qty INTEGER)")
      (* 20 rows: 5 rows per region 1..4 *)
      fun insertRows i =
        if i > 20 then ()
        else
          let
            val reg = ((i - 1) mod 4) + 1
            val prod = ((i - 1) mod 2) + 1
            val rev = Real.fromInt (reg * 100 + i)
            val qty = i
          in
            Sqlite.execParams (db, "INSERT INTO fact_sql (reg_id, prod_id, rev, qty) VALUES (?1, ?2, ?3, ?4)",
              [SqliteValue.Int (Int64.fromInt reg),
               SqliteValue.Int (Int64.fromInt prod),
               SqliteValue.Real rev,
               SqliteValue.Int (Int64.fromInt qty)]);
            insertRows (i + 1)
          end
      val () = insertRows 1

      val cReg = RelCol.int "reg_id"
      val cRegName = RelCol.string "reg_name"
      val regTbl = Rel.fromColumns [
        RelCol.fromList cReg [1, 2, 3, 4],
        RelCol.fromList cRegName ["North", "South", "East", "West"]
      ]
      val hReg = CubeDim.buildBalanced {
        dimName = "Region", hierName = "Region", hasAll = true, allCaption = "All",
        levels = [{name = "Region", keyCol = RelCol.any cReg, nameCol = SOME (RelCol.any cRegName),
                   orderByCol = NONE, propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}],
        table = regTbl
      }
      val regDim = CubeDim.makeDimension {name = "Region", keyCol = RelCol.any cReg, hierarchies = [hReg], sourceTable = SOME regTbl}

      val cProd = RelCol.int "prod_id"
      val cProdName = RelCol.string "prod_name"
      val prodTbl = Rel.fromColumns [
        RelCol.fromList cProd [1, 2],
        RelCol.fromList cProdName ["Alpha", "Beta"]
      ]
      val hProd = CubeDim.buildBalanced {
        dimName = "Product", hierName = "Product", hasAll = true, allCaption = "All",
        levels = [{name = "Product", keyCol = RelCol.any cProd, nameCol = SOME (RelCol.any cProdName),
                   orderByCol = NONE, propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}],
        table = prodTbl
      }
      val prodDim = CubeDim.makeDimension {name = "Product", keyCol = RelCol.any cProd, hierarchies = [hProd], sourceTable = SOME prodTbl}

      val sqlSchema = CubeSchema.starCube {
        name = "SqlCube",
        factTable = "fact_sql",
        dims = [
          CubeSchema.dimUsage {roleName = "Region", dimName = "Region", factKeyCol = "reg_id", dimKeyCol = "reg_id"},
          CubeSchema.dimUsage {roleName = "Product", dimName = "Product", factKeyCol = "prod_id", dimKeyCol = "prod_id"}
        ],
        measures = [
          CubeSchema.measure {name = "Rev", sourceCol = "rev", aggKind = CubeSchema.AggSum},
          {name = "Qty", sourceCol = "qty", aggKind = CubeSchema.AggSum,
           precision = CubeSchema.PrecInt64, formatString = NONE, visible = true,
           timeDim = NONE, accountDim = NONE, nonEmptyBehavior = [], description = ""}
        ]
      }
      val sqlCube =
        Cube.buildWithOptions {
          mode = CubeStore.ModeHolap,
          dialect = CubeSchema.DialectSsas,
          limits = CubeVal.defaultLimits,
          autoAdviseCuboids = true,
          maxAutoCuboids = 3,
          denseThreshold = 0.25
        } {
          schema = sqlSchema,
          dimensions = [regDim, prodDim],
          facts = [("SqlCube", Cube.FactSqlite {
            db = db,
            table = "fact_sql",
            cols = [RelCol.any cReg, RelCol.any cProd, RelCol.any (RelCol.real "rev"), RelCol.any (RelCol.int64 "qty")]
          })]
        }

      (* Filter strictly to North (reg_id = 1, only 5 of 20 rows!) *)
      val qSel = "SELECT {[Measures].[Rev], [Measures].[Qty]} ON COLUMNS, {[Product].[Product].[Alpha], [Product].[Product].[Beta]} ON ROWS FROM [SqlCube] WHERE ([Region].[Region].[North])"
      val csRolap = Cube.executeMdx (Cube.withMode CubeStore.ModeRolap sqlCube) qSel
      val csMolap = Cube.executeMdx (Cube.withMode CubeStore.ModeMolap sqlCube) qSel
      val csHolap = Cube.executeMdx sqlCube qSel
      val stRolap = CellSet.stats csRolap
      val () = Sqlite.close db
    in
      check ("SQLite FactSqlite tri-mode equivalence (ROLAP = MOLAP = HOLAP)",
             cellSetsEqual (csRolap, csMolap) andalso cellSetsEqual (csRolap, csHolap));
      check ("SQLite ROLAP selective pushdown telemetry",
             #rolapSqliteBatches stRolap >= 1
             andalso #sqliteRowsFetched stRolap < 20
             andalso not (List.null (#pushedSqls stRolap)))
    end

  fun testTriModeSemiAdditiveAndParentChild () =
    let
      val (timeDim, _) = CubeDim.buildTimeDimension {
        dimName = "Date", hierName = "Calendar",
        system = CalendarSystem.Gregorian,
        grains = [CalendarSystem.GrainMonth, CalendarSystem.GrainDay],
        range = DateRange.closed (ymd (2026, 1, 1), ymd (2026, 1, 4)),
        locale = NONE, hasAll = true
      }

      (* Parent-child Account with +, -, *, /, ~, OpWeight *)
      val cAcct = RelCol.int "acct_id"
      val cPar = RelCol.int "parent_id"
      val cName = RelCol.string "acct_name"
      val cOp = RelCol.string "unary_op"
      val cWt = RelCol.rational "wt"
      val acctTbl = Rel.fromColumns [
        RelCol.fromList cAcct [1, 2, 3, 4, 5],
        RelCol.fromOptList cPar [NONE, SOME 1, SOME 1, SOME 1, SOME 1],
        RelCol.fromList cName ["Net", "Rev", "Cost", "Memo", "Adj"],
        RelCol.fromList cOp ["+", "+", "-", "~", "0.5"],
        RelCol.fromOptList cWt [NONE, NONE, NONE, NONE, SOME (rat (1, 2))]
      ]
      val hAcct = CubeDim.buildParentChild {
        dimName = "Account", hierName = "Account", hasAll = false, allCaption = "All",
        keyCol = RelCol.any cAcct, parentCol = RelCol.any cPar,
        nameCol = SOME (RelCol.any cName), unaryOpCol = SOME cOp, weightCol = SOME cWt,
        propCols = [], maxDepth = 5, table = acctTbl
      }
      val acctDim = CubeDim.makeDimension {name = "Account", keyCol = RelCol.any cAcct, hierarchies = [hAcct], sourceTable = SOME acctTbl}

      (* Also a separate non-linear parent-child hierarchy testing * and / *)
      val cNL = RelCol.int "nl_id"
      val nlTbl = Rel.fromColumns [
        RelCol.fromList cNL [1, 2, 3, 4],
        RelCol.fromOptList cPar [NONE, SOME 1, SOME 1, SOME 1],
        RelCol.fromList cName ["Root", "Base", "Mul", "Div"],
        RelCol.fromList cOp ["+", "+", "*", "/"]
      ]
      val hNL = CubeDim.buildParentChild {
        dimName = "NL", hierName = "NL", hasAll = false, allCaption = "All",
        keyCol = RelCol.any cNL, parentCol = RelCol.any cPar,
        nameCol = SOME (RelCol.any cName), unaryOpCol = SOME cOp, weightCol = NONE,
        propCols = [], maxDepth = 5, table = nlTbl
      }
      val nlDim = CubeDim.makeDimension {name = "NL", keyCol = RelCol.any cNL, hierarchies = [hNL], sourceTable = SOME nlTbl}

      val fDate = RelCol.date "date"
      val fBal = RelCol.real "bal"
      val fAmt = RelCol.rational "amt"
      val fNlVal = RelCol.real "nl_val"

      (* Days Jan 1..4:
         Jan 1: empty for Acct 2? Wait: give Jan 2..3 non-empty, Jan 1 & Jan 4 partial/different *)
      val factSemi = Rel.fromColumns [
        RelCol.fromList fDate [ymd (2026, 1, 2), ymd (2026, 1, 3), ymd (2026, 1, 2), ymd (2026, 1, 2), ymd (2026, 1, 2)],
        RelCol.fromList cAcct [2, 2, 3, 4, 5],
        RelCol.fromList fBal  [10.0, 30.0, 4.0, 99.0, 8.0],
        RelCol.fromList fAmt  [rat (100, 1), rat (50, 1), rat (30, 1), rat (999, 1), rat (20, 1)]
      ]

      val factNl = Rel.fromColumns [
        RelCol.fromList cNL [2, 2, 3, 4],
        RelCol.fromList fNlVal [10.0, 3.0, 3.0, 4.0]
      ]

      fun acctPolicy at =
        case at of
          CubeSchema.AcctAsset => CubeSchema.AggLastNonEmpty
        | CubeSchema.AcctBalance => CubeSchema.AggLastNonEmpty
        | CubeSchema.AcctStatistical => CubeSchema.AggAvgOfChildren
        | _ => CubeSchema.AggSum

      val schema = CubeSchema.starCube {
        name = "FinSemi",
        factTable = "fact_semi",
        dims = [
          CubeSchema.dimUsage {roleName = "Date", dimName = "Date", factKeyCol = "date", dimKeyCol = "date"},
          CubeSchema.dimUsage {roleName = "Account", dimName = "Account", factKeyCol = "acct_id", dimKeyCol = "acct_id"}
        ],
        measures = [
          CubeSchema.withTimeDim ("Date", CubeSchema.measure {name = "FirstCh", sourceCol = "bal", aggKind = CubeSchema.AggFirstChild}),
          CubeSchema.withTimeDim ("Date", CubeSchema.measure {name = "LastCh", sourceCol = "bal", aggKind = CubeSchema.AggLastChild}),
          CubeSchema.withTimeDim ("Date", CubeSchema.measure {name = "FirstNE", sourceCol = "bal", aggKind = CubeSchema.AggFirstNonEmpty}),
          CubeSchema.withTimeDim ("Date", CubeSchema.measure {name = "LastNE", sourceCol = "bal", aggKind = CubeSchema.AggLastNonEmpty}),
          CubeSchema.withTimeDim ("Date", CubeSchema.measure {name = "AvgCh", sourceCol = "bal", aggKind = CubeSchema.AggAvgOfChildren}),
          {name = "AcctBal", sourceCol = "bal", aggKind = CubeSchema.AggByAccount acctPolicy,
           precision = CubeSchema.PrecReal, formatString = NONE, visible = true,
           timeDim = SOME "Date", accountDim = SOME "Account", nonEmptyBehavior = [], description = ""},
          CubeSchema.rationalMeasure {name = "Amt", sourceCol = "amt", aggKind = CubeSchema.AggSum}
        ]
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
          dimensions = [timeDim, acctDim],
          facts = [("FinSemi", Cube.FactRel factSemi)]
        }

      val nlSchema = CubeSchema.starCube {
        name = "NonLinPC",
        factTable = "fact_nl",
        dims = [CubeSchema.dimUsage {roleName = "NL", dimName = "NL", factKeyCol = "nl_id", dimKeyCol = "nl_id"}],
        measures = [CubeSchema.measure {name = "NlVal", sourceCol = "nl_val", aggKind = CubeSchema.AggSum}]
      }
      val nlCube =
        Cube.buildWithOptions {
          mode = CubeStore.ModeHolap,
          dialect = CubeSchema.DialectSsas,
          limits = CubeVal.defaultLimits,
          autoAdviseCuboids = true,
          maxAutoCuboids = 2,
          denseThreshold = 0.25
        } {
          schema = nlSchema,
          dimensions = [nlDim],
          facts = [("NonLinPC", Cube.FactRel factNl)]
        }

      (* Linear parent-child Net = +150 - 30 + 0*999 + 0.5*20 = 130 *)
      val csLin =
        assertTriModeEqual ("semi-additive + linear parent-child", cube,
          "SELECT {[Measures].[FirstCh], [Measures].[LastCh], [Measures].[FirstNE], [Measures].[LastNE], [Measures].[AvgCh], [Measures].[AcctBal], [Measures].[Amt]} ON COLUMNS, {[Account].[Account].[Net], [Account].[Account].[Rev], [Account].[Account].[Cost]} ON ROWS FROM [FinSemi] WHERE ([Date].[Calendar].[2026-01])")

      (* Non-linear parent-child Root: Base=10+3=13, Mul (times 3)=39, Div (div 4)=9.75 *)
      val csNl =
        assertTriModeEqual ("non-linear parent-child * and /", nlCube,
          "SELECT {[Measures].[NlVal]} ON COLUMNS, {[NL].[NL].[Root]} ON ROWS FROM [NonLinPC]")
    in
      check ("linear parent-child Net = 130 and semi-additive LastNE/FirstNE/AvgCh values",
             CubeVal.equal (CellSet.valueAt (csLin, [6, 0]), CubeVal.VRational (rat (130, 1)))
             andalso cellApprox (CellSet.valueAt (csLin, [2, 1]), 10.0)
             andalso cellApprox (CellSet.valueAt (csLin, [3, 1]), 30.0)
             andalso cellApprox (CellSet.valueAt (csLin, [4, 1]), 20.0)
             andalso cellApprox (CellSet.valueAt (csNl, [0, 0]), 9.75))
    end

  fun testDenseVsSparseHruCoversAndBudget () =
    let
      val cD1 = RelCol.int "d1"
      val cD2 = RelCol.int "d2"
      val cM = RelCol.real "m"
      val src = Rel.fromColumns [
        RelCol.fromList cD1 [0, 1, 2],
        RelCol.fromList cD2 [0, 2, 1],
        RelCol.fromList cM  [10.0, 20.0, 30.0]
      ]
      val meas = [CubeSchema.measure {name = "m", sourceCol = "m", aggKind = CubeSchema.AggSum}]
      val cidBase : CubeStore.cuboid_id = [("d1", 1), ("d2", 1)]
      val cidCoarse : CubeStore.cuboid_id = [("d1", 1)]

      val stDense = CubeStore.materializeCuboid {
        measureGroup = "MG", id = cidBase,
        dimKeyCols = [("d1", cD1), ("d2", cD2)], measures = meas,
        source = src, denseThreshold = 0.0
      } (CubeStore.empty 1000000)

      val stSparse = CubeStore.materializeCuboid {
        measureGroup = "MG", id = cidBase,
        dimKeyCols = [("d1", cD1), ("d2", cD2)], measures = meas,
        source = src, denseThreshold = 0.99
      } (CubeStore.empty 1000000)

      val stMulti = CubeStore.materializeCuboid {
        measureGroup = "MG", id = cidCoarse,
        dimKeyCols = [("d1", cD1)],
        measures = meas,
        source = Rel.groupBy [RelCol.any cD1] [RelExpr.Agg.sum (cM, cM)] src,
        denseThreshold = 0.0
      } stDense

      val cDense = Option.valOf (CubeStore.findExact (stDense, "MG", cidBase))
      val cSparse = Option.valOf (CubeStore.findExact (stSparse, "MG", cidBase))
      val stStatsD = hd (CubeStore.listStats stDense)
      val stStatsS = hd (CubeStore.listStats stSparse)

      val bestForCoarse = Option.valOf (CubeStore.findBestCovering (stMulti, "MG", cidCoarse))

      (* HRU greedy advisor *)
      val plan = CubeStore.adviseHru {
        dims = [("Date", [2, 8, 24]), ("Geo", [3, 15, 100]), ("Prod", [4, 20])],
        baseFactRows = 10000,
        bytesPerCell = 24,
        budgetBytes = 4096,
        maxCuboids = 4,
        workload = SOME [[("Date", 1), ("Geo", 1)], [("Date", 2)]]
      }
    in
      check ("DenseTile vs SparseCsr layout selection and probe/rollupFrom parity",
             #layout stStatsD = CubeStore.DenseTile
             andalso #layout stStatsS = CubeStore.SparseCsr
             andalso cellApprox (CubeStore.probe (cDense, [1, 2], "m"), 20.0)
             andalso cellApprox (CubeStore.probe (cSparse, [1, 2], "m"), 20.0)
             andalso CubeVal.isEmpty (CubeStore.probe (cDense, [0, 1], "m"))
             andalso CubeVal.isEmpty (CubeStore.probe (cSparse, [0, 1], "m"))
             andalso cellApprox (CubeStore.rollupFrom (cDense, [(0, [0, 1])], "m"), 30.0)
             andalso cellApprox (CubeStore.rollupFrom (cSparse, [(0, [0, 1])], "m"), 30.0));

      check ("covers and findBestCovering select smallest covering cuboid",
             CubeStore.covers ([("d1", 2), ("d2", 1)], [("d1", 1)])
             andalso not (CubeStore.covers ([("d1", 1)], [("d1", 1), ("d2", 1)]))
             andalso not (CubeStore.covers ([("d1", 1)], [("d1", 2)]))
             andalso cellApprox (CubeStore.probe (bestForCoarse, [2], "m"), 30.0));

      check ("adviseHru strictly respects budgetBytes and maxCuboids",
             #estimatedBytes plan <= 4096
             andalso List.length (#selected plan) <= 4
             andalso #estimatedSpeedup plan >= 1.0
             andalso #latticeNodes plan > 0);

      Expect.raises ("materializeCuboid exceeding budgetBytes raises StoreError",
        fn CubeStore.StoreError _ => true | _ => false,
        fn () => ignore (CubeStore.materializeCuboid {
          measureGroup = "MG", id = cidBase,
          dimKeyCols = [("d1", cD1), ("d2", cD2)], measures = meas,
          source = src, denseThreshold = 0.0
        } (CubeStore.empty 8)))
    end

  fun testBackendSourceAndApplyDeltaIvm () =
    let
      val cReg = RelCol.int "reg_id"
      val cRegName = RelCol.string "reg_name"
      val regTbl = Rel.fromColumns [
        RelCol.fromList cReg [1, 2, 3],
        RelCol.fromList cRegName ["North", "South", "East"]
      ]
      val hReg = CubeDim.buildBalanced {
        dimName = "Region", hierName = "Region", hasAll = true, allCaption = "All",
        levels = [{name = "Region", keyCol = RelCol.any cReg, nameCol = SOME (RelCol.any cRegName),
                   orderByCol = NONE, propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}],
        table = regTbl
      }
      val regDim = CubeDim.makeDimension {name = "Region", keyCol = RelCol.any cReg, hierarchies = [hReg], sourceTable = SOME regTbl}

      val cProd = RelCol.int "prod_id"
      val cProdName = RelCol.string "prod_name"
      val prodTbl = Rel.fromColumns [
        RelCol.fromList cProd [10, 20],
        RelCol.fromList cProdName ["A", "B"]
      ]
      val hProd = CubeDim.buildBalanced {
        dimName = "Product", hierName = "Product", hasAll = true, allCaption = "All",
        levels = [{name = "Product", keyCol = RelCol.any cProd, nameCol = SOME (RelCol.any cProdName),
                   orderByCol = NONE, propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}],
        table = prodTbl
      }
      val prodDim = CubeDim.makeDimension {name = "Product", keyCol = RelCol.any cProd, hierarchies = [hProd], sourceTable = SOME prodTbl}

      val fSales = RelCol.real "sales"
      val baseRows = Rel.fromColumns [
        RelCol.fromList cReg [1, 1, 2, 3],
        RelCol.fromList cProd [10, 20, 10, 20],
        RelCol.fromList fSales [100.0, 200.0, 300.0, 400.0]
      ]

      val schema = CubeSchema.starCube {
        name = "IvmCube",
        factTable = "fact_ivm",
        dims = [
          CubeSchema.dimUsage {roleName = "Region", dimName = "Region", factKeyCol = "reg_id", dimKeyCol = "reg_id"},
          CubeSchema.dimUsage {roleName = "Product", dimName = "Product", factKeyCol = "prod_id", dimKeyCol = "prod_id"}
        ],
        measures = [
          CubeSchema.measure {name = "Sales", sourceCol = "sales", aggKind = CubeSchema.AggSum},
          CubeSchema.measure {name = "AvgSales", sourceCol = "sales", aggKind = CubeSchema.AggAvg},
          CubeSchema.measure {name = "RowCnt", sourceCol = "", aggKind = CubeSchema.AggCount}
        ]
      }

      val c0 =
        Cube.materializeCuboids ("IvmCube", [[("Region", 1), ("Product", 1)], [("Region", 1)], []])
          (Cube.build {schema = schema, dimensions = [regDim, prodDim], facts = [("IvmCube", Cube.FactRel baseRows)]})

      (* 1. CubeStore.toBackendSource via Rel.fromBackend *)
      val bSrc = Option.valOf (Cube.cuboidAsBackend ("IvmCube", [("Region", 1), ("Product", 1)]) c0)
      val cSumOut = RelCol.real "sum_sales"
      val cRegCol = RelCol.int "Region"
      val cSalesCol = RelCol.real "Sales"
      val rPush =
        Rel.limit 2
          (Rel.groupBy [RelCol.any cRegCol] [RelExpr.Agg.sum (cSumOut, cSalesCol)]
            (Rel.filter (RelExpr.ge (RelExpr.col cSalesCol, RelExpr.litReal 150.0))
              (Rel.fromBackend bSrc)))
      val mPush = Rel.materialize rPush
      val telPush = Rel.lastTelemetry mPush

      (* HAVING fallback: filter AFTER groupBy *)
      val rHaving =
        Rel.filter (RelExpr.gt (RelExpr.col cSumOut, RelExpr.litReal 350.0))
          (Rel.groupBy [RelCol.any cRegCol] [RelExpr.Agg.sum (cSumOut, cSalesCol)]
            (Rel.fromBackend bSrc))
      val mHaving = Rel.materialize rHaving

      (* 2. Cube.applyDelta (RelIvm) == Cube.refresh *)
      val delRel = Rel.fromColumns [
        RelCol.fromList cReg [1],
        RelCol.fromList cProd [10],
        RelCol.fromList fSales [100.0]
      ]
      val insRel = Rel.fromColumns [
        RelCol.fromList cReg [1, 2],
        RelCol.fromList cProd [10, 20],
        RelCol.fromList fSales [250.0, 150.0]
      ]
      val cDelta = Cube.applyDelta {measureGroup = "IvmCube", insertions = insRel, deletions = delRel} c0
      val cRefreshed = Cube.refresh cDelta
      val qCheck =
        "SELECT {[Measures].[Sales], [Measures].[AvgSales], [Measures].[RowCnt]} ON COLUMNS, {[Region].[Region].Members} ON ROWS FROM [IvmCube]"
      val csDelta = Cube.executeMdx cDelta qCheck
      val csRef = Cube.executeMdx cRefreshed qCheck
      val csDeltaRolap = Cube.executeMdx (Cube.withMode CubeStore.ModeRolap cDelta) qCheck
    in
      check ("CubeStore.toBackendSource Rel.fromBackend pushdown & HAVING fallback",
             Rel.nrows mPush = 2
             andalso #pushedFilter telPush
             andalso #pushedGroupBy telPush
             andalso #pushedLimit telPush = SOME 2
             andalso Rel.nrows mHaving = 1
             andalso approx (Vector.sub (Rel.getCol cSumOut mHaving, 0), 400.0));

      check ("Cube.applyDelta (RelIvm) equals full Cube.refresh and ROLAP across AggSum/AggAvg/AggCount",
             cellSetsEqual (csDelta, csRef)
             andalso cellSetsEqual (csDelta, csDeltaRolap)
             andalso cellApprox (CellSet.valueAt (csDelta, [0, 0]), 1300.0)
             andalso cellApprox (CellSet.valueAt (csDelta, [2, 0]), 5.0))
    end

  fun testStorageEdgeRegressions () =
    let
      val cGeo = RelCol.string "geo"
      val geoTbl = Rel.fromColumns [RelCol.fromList cGeo ["NYC", "BOS"]]
      val geoH = CubeDim.buildBalanced {
        dimName = "Geo", hierName = "Geo", hasAll = true, allCaption = "All",
        levels = [{name = "City", keyCol = RelCol.any cGeo, nameCol = NONE, orderByCol = NONE,
                   propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}],
        table = geoTbl
      }
      val geoD = CubeDim.makeDimension {name = "Geo", keyCol = RelCol.any cGeo, hierarchies = [geoH], sourceTable = SOME geoTbl}

      (* Regression 1: FactSqlite mixed TEXT PrecRational + PrecReal + AggCount(sourceCol = "") *)
      val dbTxt = Sqlite.openMemory ()
      val () = Sqlite.exec (dbTxt, "CREATE TABLE ft (geo TEXT, amt REAL, ramt TEXT); INSERT INTO ft VALUES ('NYC', 10.0, '1/3');")
      val cAmt = RelCol.real "amt"
      val schemaTxt = CubeSchema.starCube {
        name = "TxtSql", factTable = "ft",
        dims = [CubeSchema.dimUsage {roleName = "Geo", dimName = "Geo", factKeyCol = "geo", dimKeyCol = "geo"}],
        measures = [
          CubeSchema.measure {name = "SumAmt", sourceCol = "amt", aggKind = CubeSchema.AggSum},
          {name = "CntRow", sourceCol = "", aggKind = CubeSchema.AggCount, precision = CubeSchema.PrecInt64,
           formatString = NONE, visible = true, timeDim = NONE, accountDim = NONE, nonEmptyBehavior = [], description = ""},
          CubeSchema.rationalMeasure {name = "RatAmt", sourceCol = "ramt", aggKind = CubeSchema.AggSum}
        ]
      }
      val cTxt = Cube.buildWithOptions {
        mode = CubeStore.ModeRolap, dialect = CubeSchema.DialectSsas, limits = CubeVal.defaultLimits,
        autoAdviseCuboids = false, maxAutoCuboids = 4, denseThreshold = 0.25
      } {schema = schemaTxt, dimensions = [geoD],
         facts = [("TxtSql", Cube.FactSqlite {db = dbTxt, table = "ft",
                    cols = [RelCol.any cGeo, RelCol.any cAmt, RelCol.any (RelCol.string "ramt")]})]}
      val txtSqlOk =
        (let
           val cs = Cube.executeMdx cTxt "SELECT {[Measures].[SumAmt], [Measures].[CntRow], [Measures].[RatAmt]} ON COLUMNS FROM [TxtSql]"
         in
           cellApprox (CellSet.valueAt (cs, [0]), 10.0)
           andalso CubeVal.equal (CellSet.valueAt (cs, [1]), CubeVal.VInt64 (1 : Int64.int))
           andalso CubeVal.equal (CellSet.valueAt (cs, [2]), CubeVal.VRational (rat (1, 3)))
         end) handle _ => false
      val () = Sqlite.close dbTxt

      (* Regression 2: ModeMolap AggDistinctCount on KString column materializes cuboid *)
      val cTag = RelCol.string "tag"
      val dcFact = Rel.fromColumns [
        RelCol.fromList cGeo ["NYC", "NYC", "BOS"],
        RelCol.fromList cTag ["t1", "t1", "t2"]
      ]
      val dcSchema = CubeSchema.starCube {
        name = "DcStr", factTable = "f",
        dims = [CubeSchema.dimUsage {roleName = "Geo", dimName = "Geo", factKeyCol = "geo", dimKeyCol = "geo"}],
        measures = [{name = "DcTag", sourceCol = "tag", aggKind = CubeSchema.AggDistinctCount, precision = CubeSchema.PrecInt64,
                     formatString = NONE, visible = true, timeDim = NONE, accountDim = NONE, nonEmptyBehavior = [], description = ""}]
      }
      val cDcMolap = Cube.buildWithOptions {
        mode = CubeStore.ModeMolap, dialect = CubeSchema.DialectSsas, limits = CubeVal.defaultLimits,
        autoAdviseCuboids = false, maxAutoCuboids = 4, denseThreshold = 0.25
      } {schema = dcSchema, dimensions = [geoD], facts = [("DcStr", Cube.FactRel dcFact)]}
      val dcCsM = Cube.executeMdx cDcMolap "SELECT {[Measures].[DcTag]} ON COLUMNS, {[Geo].[Geo].[City].[NYC], [Geo].[Geo].[City].[BOS]} ON ROWS FROM [DcStr]"
      val dcCsR = Cube.executeMdx (Cube.withMode CubeStore.ModeRolap cDcMolap) "SELECT {[Measures].[DcTag]} ON COLUMNS, {[Geo].[Geo].[City].[NYC], [Geo].[Geo].[City].[BOS]} ON ROWS FROM [DcStr]"

      (* Regression 3: Cube.applyDelta deleting non-null row leaving surviving NULL row in same cell (DenseTile & SparseCsr) *)
      val cRat = RelCol.rational "ramt"
      val nullFact = Rel.fromColumns [
        RelCol.fromOptList cGeo [SOME "NYC", SOME "NYC", SOME "BOS"],
        RelCol.fromOptList cAmt [NONE, SOME 10.0, SOME 20.0],
        RelCol.fromOptList cRat [NONE, SOME (rat (10, 1)), SOME (rat (20, 1))]
      ]
      val nullSchema = CubeSchema.starCube {
        name = "NullDel", factTable = "f",
        dims = [CubeSchema.dimUsage {roleName = "Geo", dimName = "Geo", factKeyCol = "geo", dimKeyCol = "geo"}],
        measures = [
          CubeSchema.measure {name = "SumAmt", sourceCol = "amt", aggKind = CubeSchema.AggSum},
          CubeSchema.rationalMeasure {name = "SumRat", sourceCol = "ramt", aggKind = CubeSchema.AggSum}
        ]
      }
      val delNonNull = Rel.fromColumns [
        RelCol.fromOptList cGeo [SOME "NYC"],
        RelCol.fromOptList cAmt [SOME 10.0],
        RelCol.fromOptList cRat [SOME (rat (10, 1))]
      ]
      val emptyNullF = Rel.empty [RelCol.any cGeo, RelCol.any cAmt, RelCol.any cRat]
      fun checkNullDel thresh =
        let
          val c0 = Cube.buildWithOptions {
            mode = CubeStore.ModeMolap, dialect = CubeSchema.DialectSsas, limits = CubeVal.defaultLimits,
            autoAdviseCuboids = false, maxAutoCuboids = 4, denseThreshold = thresh
          } {schema = nullSchema, dimensions = [geoD], facts = [("NullDel", Cube.FactRel nullFact)]}
          val cAfter = Cube.applyDelta {measureGroup = "NullDel", insertions = emptyNullF, deletions = delNonNull} c0
          val cRef = Cube.refresh cAfter
          val q = "SELECT {[Measures].[SumAmt], [Measures].[SumRat]} ON COLUMNS, {[Geo].[Geo].[All], [Geo].[Geo].[City].[NYC], [Geo].[Geo].[City].[BOS]} ON ROWS FROM [NullDel]"
        in
          not (List.null (Cube.cuboidStats c0))
          andalso cellSetsEqual (Cube.executeMdx cAfter q, Cube.executeMdx cRef q)
        end
      (* Regression 4: Exact tri-mode equivalence (ROLAP = MOLAP = HOLAP) for a Ragged hierarchy with hideEmpty = true *)
      val cRagId = RelCol.int "geo_id"
      val cRagCountry = RelCol.string "country"
      val cRagState = RelCol.string "state"
      val cRagCity = RelCol.string "city"
      val ragTbl = Rel.fromColumns [
        RelCol.fromList cRagId [1, 2, 3],
        RelCol.fromList cRagCountry ["USA", "USA", "Singapore"],
        RelCol.fromOptList cRagState [SOME "NY", NONE, SOME ""],
        RelCol.fromList cRagCity ["NYC", "Washington", "Singapore City"]
      ]
      val hRag = CubeDim.buildRagged {
        dimName = "GeoRag", hierName = "GeoRag", hasAll = true, allCaption = "All",
        levels = [
          {name = "Country", keyCol = RelCol.any cRagCountry, nameCol = NONE, orderByCol = NONE,
           propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false},
          {name = "State", keyCol = RelCol.any cRagState, nameCol = NONE, orderByCol = NONE,
           propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = true},
          {name = "City", keyCol = RelCol.any cRagId, nameCol = SOME (RelCol.any cRagCity), orderByCol = NONE,
           propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = true}
        ],
        table = ragTbl
      }
      val ragDim = CubeDim.makeDimension {
        name = "GeoRag", keyCol = RelCol.any cRagId, hierarchies = [hRag], sourceTable = SOME ragTbl
      }
      val ragFact = Rel.fromColumns [
        RelCol.fromList cRagId [1, 2, 3],
        RelCol.fromList cAmt [100.0, 40.0, 60.0]
      ]
      val ragSchema = CubeSchema.starCube {
        name = "RagCube", factTable = "f_rag",
        dims = [CubeSchema.dimUsage {roleName = "GeoRag", dimName = "GeoRag", factKeyCol = "geo_id", dimKeyCol = "geo_id"}],
        measures = [CubeSchema.measure {name = "Sales", sourceCol = "amt", aggKind = CubeSchema.AggSum}]
      }
      val ragCube = Cube.buildWithOptions {
        mode = CubeStore.ModeHolap, dialect = CubeSchema.DialectSsas, limits = CubeVal.defaultLimits,
        autoAdviseCuboids = true, maxAutoCuboids = 4, denseThreshold = 0.25
      } {schema = ragSchema, dimensions = [ragDim], facts = [("RagCube", Cube.FactRel ragFact)]}
      val ragCs =
        assertTriModeEqual ("ragged hideEmpty=true hierarchy", ragCube,
          "SELECT {[Measures].[Sales]} ON COLUMNS, "
          ^ "{[GeoRag].[GeoRag].[All], [GeoRag].[GeoRag].[USA], [GeoRag].[GeoRag].[USA].[NY], "
          ^ "[GeoRag].[GeoRag].[USA].[NY].[NYC], [GeoRag].[GeoRag].[USA].[Washington], "
          ^ "[GeoRag].[GeoRag].[Singapore], [GeoRag].[GeoRag].[Singapore].[Singapore City]} ON ROWS FROM [RagCube]")
    in
      check ("Ragged hideEmpty=true expected rollups across [All], intermediate, shallow, and full-depth leaves",
             cellApprox (CellSet.valueAt (ragCs, [0, 0]), 200.0)
             andalso cellApprox (CellSet.valueAt (ragCs, [0, 1]), 140.0)
             andalso cellApprox (CellSet.valueAt (ragCs, [0, 2]), 100.0)
             andalso cellApprox (CellSet.valueAt (ragCs, [0, 3]), 100.0)
             andalso cellApprox (CellSet.valueAt (ragCs, [0, 4]), 40.0)
             andalso cellApprox (CellSet.valueAt (ragCs, [0, 5]), 60.0)
             andalso cellApprox (CellSet.valueAt (ragCs, [0, 6]), 60.0));
      check ("FactSqlite mixed TEXT PrecRational + PrecReal + AggCount('') succeeds", txtSqlOk);
      check ("ModeMolap AggDistinctCount on KString materializes cuboid and matches ROLAP",
             Option.isSome (Cube.cuboidAsBackend ("DcStr", [("Geo", 1)]) cDcMolap)
             andalso cellSetsEqual (dcCsM, dcCsR));
      check ("applyDelta delete non-null leaving NULL row matches refresh (DenseTile & SparseCsr)",
             checkNullDel 0.1 andalso checkNullDel 1.5)
    end

  fun testAuditStorageHruRegressions () =
    let
      (* 1. HRU Cardenas estimator accuracy, speedup, huge 100-dim lattice, and Int.maxInt budget *)
      val planExact = CubeStore.adviseHru {
        dims = [("Date", [2, 8, 24]), ("Geo", [3, 15, 100]), ("Prod", [4, 20])],
        baseFactRows = 10000,
        bytesPerCell = 24,
        budgetBytes = 4096,
        maxCuboids = 4,
        workload = SOME [[("Date", 1), ("Geo", 1)], [("Date", 2)]]
      }
      val coversW1 = List.exists (fn c => CubeStore.covers (c, [("Date", 1), ("Geo", 1)])) (#selected planExact)
      val coversW2 = List.exists (fn c => CubeStore.covers (c, [("Date", 2)])) (#selected planExact)

      val hugeDims = List.tabulate (100, fn i => ("D" ^ Int.toString i, [10, 1000]))
      val maxBudget = Option.getOpt (Int.maxInt, 1000000000)
      val planHuge = CubeStore.adviseHru {
        dims = hugeDims,
        baseFactRows = 50000,
        bytesPerCell = 24,
        budgetBytes = maxBudget,
        maxCuboids = 3,
        workload = SOME [[("D0", 1)], [("D1", 1), ("D2", 1)]]
      }

      (* 2. Case-insensitive CubeStore.covers & findExact & DenseTile probe Int.minInt overflow guard *)
      val cD1 = RelCol.int "d1"
      val cM = RelCol.real "m"
      val tinySrc = Rel.fromColumns [
        RelCol.fromList cD1 [1, 2],
        RelCol.fromList cM [10.0, 20.0]
      ]
      val measM = [CubeSchema.measure {name = "m", sourceCol = "m", aggKind = CubeSchema.AggSum}]
      val stCase = CubeStore.materializeCuboid {
        measureGroup = "MG", id = [("Region", 1)],
        dimKeyCols = [("region", cD1)], measures = measM,
        source = tinySrc, denseThreshold = 0.0
      } (CubeStore.empty 100000)
      val foundCase = CubeStore.findExact (stCase, "mg", [("region", 1)])
      val probeMinOk =
        case (foundCase, Int.minInt) of
          (SOME c, SOME mn) => CubeVal.isEmpty (CubeStore.probe (c, [mn], "m"))
        | (SOME _, NONE) => true
        | _ => false

      (* 3. Multi-hierarchy dimension: non-default hierarchy in ModeHolap/ModeMolap must not collide with default hierarchy cuboid *)
      val cId = RelCol.int "geo_id"
      val cReg = RelCol.string "reg"
      val cZone = RelCol.string "zone"
      val mhTbl = Rel.fromColumns [
        RelCol.fromList cId   [1, 2, 3],
        RelCol.fromList cReg  ["North", "North", "South"],
        RelCol.fromList cZone ["Z2",    "Z1",    "Z1"]
      ]
      val hByReg = CubeDim.buildBalanced {
        dimName = "Geo", hierName = "ByReg", hasAll = true, allCaption = "All",
        levels = [
          {name = "Reg", keyCol = RelCol.any cReg, nameCol = NONE, orderByCol = NONE,
           propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false},
          {name = "Leaf", keyCol = RelCol.any cId, nameCol = NONE, orderByCol = NONE,
           propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}
        ],
        table = mhTbl
      }
      val hByZone = CubeDim.buildBalanced {
        dimName = "Geo", hierName = "ByZone", hasAll = true, allCaption = "All",
        levels = [
          {name = "Zone", keyCol = RelCol.any cZone, nameCol = NONE, orderByCol = NONE,
           propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false},
          {name = "Leaf", keyCol = RelCol.any cId, nameCol = NONE, orderByCol = NONE,
           propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}
        ],
        table = mhTbl
      }
      val mhDim = CubeDim.makeDimension {
        name = "Geo", keyCol = RelCol.any cId, hierarchies = [hByReg, hByZone], sourceTable = SOME mhTbl
      }
      val mhFact = Rel.fromColumns [
        RelCol.fromList cId [1, 2, 3],
        RelCol.fromList (RelCol.real "sales") [10.0, 20.0, 100.0]
      ]
      val mhSchema = CubeSchema.starCube {
        name = "MhCube", factTable = "f",
        dims = [CubeSchema.dimUsage {roleName = "Geo", dimName = "Geo", factKeyCol = "geo_id", dimKeyCol = "geo_id"}],
        measures = [CubeSchema.measure {name = "Sales", sourceCol = "sales", aggKind = CubeSchema.AggSum}]
      }
      val mhCube =
        Cube.materializeCuboids ("MhCube", [[("Geo", 1)], [("Geo", 2)]])
          (Cube.buildWithOptions {
            mode = CubeStore.ModeHolap, dialect = CubeSchema.DialectSsas, limits = CubeVal.defaultLimits,
            autoAdviseCuboids = false, maxAutoCuboids = 4, denseThreshold = 0.0
          } {schema = mhSchema, dimensions = [mhDim], facts = [("MhCube", Cube.FactRel mhFact)]})
      (* In ByZone: Z1 = ids {2,3} = 120.0, Z2 = id {1} = 10.0.
         In ByReg: North = ids {1,2} = 30.0, South = id {3} = 100.0. *)
      val csMhZone =
        assertTriModeEqual ("multi-hierarchy non-default ByZone", mhCube,
          "SELECT {[Measures].[Sales]} ON COLUMNS, {[Geo].[ByZone].[Z1], [Geo].[ByZone].[Z2]} ON ROWS FROM [MhCube]")

      (* 4. SQLite TEXT decimal PrecRational exactness ("0.1" + "0.2" = 3/10, "1.25e-2" = 1/80) *)
      val dbDec = Sqlite.openMemory ()
      val () = Sqlite.exec (dbDec, "CREATE TABLE fd (k INTEGER, amt TEXT); INSERT INTO fd VALUES (1, '0.1'), (1, '0.2'), (2, '1.25e-2');")
      val cK = RelCol.int "k"
      val kTbl = Rel.fromColumns [RelCol.fromList cK [1, 2]]
      val hK = CubeDim.buildBalanced {
        dimName = "K", hierName = "K", hasAll = true, allCaption = "All",
        levels = [{name = "K", keyCol = RelCol.any cK, nameCol = NONE, orderByCol = NONE,
                   propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}],
        table = kTbl
      }
      val dK = CubeDim.makeDimension {name = "K", keyCol = RelCol.any cK, hierarchies = [hK], sourceTable = SOME kTbl}
      val decSchema = CubeSchema.starCube {
        name = "DecSql", factTable = "fd",
        dims = [CubeSchema.dimUsage {roleName = "K", dimName = "K", factKeyCol = "k", dimKeyCol = "k"}],
        measures = [CubeSchema.rationalMeasure {name = "Amt", sourceCol = "amt", aggKind = CubeSchema.AggSum}]
      }
      val cDec = Cube.buildWithOptions {
        mode = CubeStore.ModeRolap, dialect = CubeSchema.DialectSsas, limits = CubeVal.defaultLimits,
        autoAdviseCuboids = false, maxAutoCuboids = 2, denseThreshold = 0.25
      } {schema = decSchema, dimensions = [dK],
         facts = [("DecSql", Cube.FactSqlite {db = dbDec, table = "fd", cols = [RelCol.any cK, RelCol.any (RelCol.string "amt")]})]}
      val csDec = Cube.executeMdx cDec "SELECT {[Measures].[Amt]} ON COLUMNS, {[K].[K].&[1], [K].[K].&[2]} ON ROWS FROM [DecSql]"
      val () = Sqlite.close dbDec

      (* 5. Parent-child OpMul/OpDiv skips empty child rather than wiping out parent total *)
      val cPar = RelCol.int "par"
      val cNm = RelCol.string "nm"
      val cOp = RelCol.string "op"
      val pcTbl = Rel.fromColumns [
        RelCol.fromList cK [1, 2, 3],
        RelCol.fromOptList cPar [NONE, SOME 1, SOME 1],
        RelCol.fromList cNm ["Root", "Base", "EmptyMul"],
        RelCol.fromList cOp ["+", "+", "*"]
      ]
      val hPc = CubeDim.buildParentChild {
        dimName = "PC", hierName = "PC", hasAll = false, allCaption = "All",
        keyCol = RelCol.any cK, parentCol = RelCol.any cPar,
        nameCol = SOME (RelCol.any cNm), unaryOpCol = SOME cOp, weightCol = NONE,
        propCols = [], maxDepth = 5, table = pcTbl
      }
      val dPc = CubeDim.makeDimension {name = "PC", keyCol = RelCol.any cK, hierarchies = [hPc], sourceTable = SOME pcTbl}
      val pcFact = Rel.fromColumns [RelCol.fromList cK [2], RelCol.fromList (RelCol.real "v") [42.0]]
      val pcSchema = CubeSchema.starCube {
        name = "PcMulEmpty", factTable = "f",
        dims = [CubeSchema.dimUsage {roleName = "PC", dimName = "PC", factKeyCol = "k", dimKeyCol = "k"}],
        measures = [CubeSchema.measure {name = "V", sourceCol = "v", aggKind = CubeSchema.AggSum}]
      }
      val cPc = Cube.build {schema = pcSchema, dimensions = [dPc], facts = [("PcMulEmpty", Cube.FactRel pcFact)]}
      val csPc = Cube.executeMdx cPc "SELECT {[Measures].[V]} ON COLUMNS, {[PC].[PC].[Root]} ON ROWS FROM [PcMulEmpty]"

      (* 6. DenseTile applyDelta inserting NULL row for AggMin/AggMax into previously empty slot stays Empty *)
      val cX = RelCol.int "x"
      val cY = RelCol.int "y"
      val cVal = RelCol.real "v"
      val xTbl = Rel.fromColumns [RelCol.fromList cX [1, 2]]
      val yTbl = Rel.fromColumns [RelCol.fromList cY [1, 2]]
      val hX = CubeDim.buildBalanced {
        dimName = "X", hierName = "X", hasAll = true, allCaption = "All",
        levels = [{name = "X", keyCol = RelCol.any cX, nameCol = NONE, orderByCol = NONE,
                   propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}],
        table = xTbl
      }
      val hY = CubeDim.buildBalanced {
        dimName = "Y", hierName = "Y", hasAll = true, allCaption = "All",
        levels = [{name = "Y", keyCol = RelCol.any cY, nameCol = NONE, orderByCol = NONE,
                   propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}],
        table = yTbl
      }
      val dX = CubeDim.makeDimension {name = "X", keyCol = RelCol.any cX, hierarchies = [hX], sourceTable = SOME xTbl}
      val dY = CubeDim.makeDimension {name = "Y", keyCol = RelCol.any cY, hierarchies = [hY], sourceTable = SOME yTbl}
      (* Occupy (1,1), (1,2), (2,1) -> 75% dense -> DenseTile; (2,2) starts empty! *)
      val mmFact0 = Rel.fromColumns [
        RelCol.fromList cX [1, 1, 2],
        RelCol.fromList cY [1, 2, 1],
        RelCol.fromOptList cVal [SOME 5.0, SOME 7.0, SOME 9.0]
      ]
      val mmInsNull = Rel.fromColumns [
        RelCol.fromList cX [2],
        RelCol.fromList cY [2],
        RelCol.fromOptList cVal [NONE]
      ]
      val mmEmpty = Rel.empty [RelCol.any cX, RelCol.any cY, RelCol.any cVal]
      val mmSchema = CubeSchema.starCube {
        name = "MinMaxNull", factTable = "f",
        dims = [
          CubeSchema.dimUsage {roleName = "X", dimName = "X", factKeyCol = "x", dimKeyCol = "x"},
          CubeSchema.dimUsage {roleName = "Y", dimName = "Y", factKeyCol = "y", dimKeyCol = "y"}
        ],
        measures = [
          CubeSchema.measure {name = "MinV", sourceCol = "v", aggKind = CubeSchema.AggMin},
          CubeSchema.measure {name = "MaxV", sourceCol = "v", aggKind = CubeSchema.AggMax}
        ]
      }
      val cMm0 = Cube.buildWithOptions {
        mode = CubeStore.ModeMolap, dialect = CubeSchema.DialectSsas, limits = CubeVal.defaultLimits,
        autoAdviseCuboids = false, maxAutoCuboids = 2, denseThreshold = 0.0
      } {schema = mmSchema, dimensions = [dX, dY], facts = [("MinMaxNull", Cube.FactRel mmFact0)]}
      val cMm1 = Cube.applyDelta {measureGroup = "MinMaxNull", insertions = mmInsNull, deletions = mmEmpty} cMm0
      val csMm1 = Cube.executeMdx cMm1 "SELECT {[Measures].[MinV], [Measures].[MaxV]} ON COLUMNS FROM [MinMaxNull] WHERE ([X].[X].&[2], [Y].[Y].&[2])"
      val csMmRef = Cube.executeMdx (Cube.refresh cMm1) "SELECT {[Measures].[MinV], [Measures].[MaxV]} ON COLUMNS FROM [MinMaxNull] WHERE ([X].[X].&[2], [Y].[Y].&[2])"

      (* 7. Order-independent NaN in AggMin/AggMax across ROLAP = MOLAP = HOLAP *)
      val nanV = 0.0 / 0.0
      val nanFact1 = Rel.fromColumns [
        RelCol.fromList cK [1, 1],
        RelCol.fromList cVal [nanV, 5.0]
      ]
      val nanFact2 = Rel.fromColumns [
        RelCol.fromList cK [1, 1],
        RelCol.fromList cVal [5.0, nanV]
      ]
      val nanSchema = CubeSchema.starCube {
        name = "NanMm", factTable = "f",
        dims = [CubeSchema.dimUsage {roleName = "K", dimName = "K", factKeyCol = "k", dimKeyCol = "k"}],
        measures = [
          CubeSchema.measure {name = "MinV", sourceCol = "v", aggKind = CubeSchema.AggMin},
          CubeSchema.measure {name = "MaxV", sourceCol = "v", aggKind = CubeSchema.AggMax}
        ]
      }
      val cNan1 = Cube.build {schema = nanSchema, dimensions = [dK], facts = [("NanMm", Cube.FactRel nanFact1)]}
      val cNan2 = Cube.build {schema = nanSchema, dimensions = [dK], facts = [("NanMm", Cube.FactRel nanFact2)]}
      val qNan = "SELECT {[Measures].[MinV], [Measures].[MaxV]} ON COLUMNS FROM [NanMm] WHERE ([K].[K].&[1])"
      val csNan1R = Cube.executeMdx (Cube.withMode CubeStore.ModeRolap cNan1) qNan
      val csNan1M = Cube.executeMdx (Cube.withMode CubeStore.ModeMolap cNan1) qNan
      val csNan2M = Cube.executeMdx (Cube.withMode CubeStore.ModeMolap cNan2) qNan
    in
      check ("HRU Cardenas advisor selects covering low-cardinality cuboids with high speedup and handles 100-dim lattice + Int.maxInt budget",
             coversW1 andalso coversW2
             andalso #estimatedBytes planExact <= 4096
             andalso #estimatedSpeedup planExact > 50.0
             andalso not (List.null (#selected planHuge))
             andalso #estimatedSpeedup planHuge > 1.0);

      check ("case-insensitive CubeStore.covers/findExact and DenseTile Int.minInt probe safety",
             CubeStore.covers ([("Region", 2)], [("region", 1)])
             andalso Option.isSome foundCase
             andalso probeMinOk);

      check ("multi-hierarchy non-default hierarchy ByZone matches across ROLAP/MOLAP/HOLAP without cuboid collision",
             cellApprox (CellSet.valueAt (csMhZone, [0, 0]), 120.0)
             andalso cellApprox (CellSet.valueAt (csMhZone, [0, 1]), 10.0));

      check ("SQLite TEXT decimal PrecRational preserves exact 3/10 and 1/80 without binary64 drift",
             CubeVal.equal (CellSet.valueAt (csDec, [0, 0]), CubeVal.VRational (rat (3, 10)))
             andalso CubeVal.equal (CellSet.valueAt (csDec, [0, 1]), CubeVal.VRational (rat (1, 80))));

      check ("Parent-child OpMul skips Empty child without wiping parent value",
             cellApprox (CellSet.valueAt (csPc, [0, 0]), 42.0));

      check ("DenseTile applyDelta inserting NULL for AggMin/AggMax into empty cell keeps cell Empty",
             CubeVal.isEmpty (CellSet.valueAt (csMm1, [0]))
             andalso CubeVal.isEmpty (CellSet.valueAt (csMm1, [1]))
             andalso cellSetsEqual (csMm1, csMmRef));

      check ("AggMin/AggMax NaN handling is order-independent and agrees between ROLAP and MOLAP",
             cellApprox (CellSet.valueAt (csNan1R, [0]), 5.0)
             andalso cellApprox (CellSet.valueAt (csNan1M, [0]), 5.0)
             andalso cellApprox (CellSet.valueAt (csNan2M, [0]), 5.0)
             andalso (case CellSet.valueAt (csNan1R, [1]) of CubeVal.VReal r => Real.isNan r | _ => false)
             andalso (case CellSet.valueAt (csNan1M, [1]) of CubeVal.VReal r => Real.isNan r | _ => false)
             andalso (case CellSet.valueAt (csNan2M, [1]) of CubeVal.VReal r => Real.isNan r | _ => false))
    end

  val tests =
    Test.describe "cube/storage_hru"
      [Test.it "TriMode-star-snowflake-and-virtual" testTriModeStarSnowflakeAndVirtual,
       Test.it "TriMode-SQLite-pushdown-and-telemetry" testTriModeSqlitePushdown,
       Test.it "TriMode-semi-additive-and-parent-child" testTriModeSemiAdditiveAndParentChild,
       Test.it "DenseTile-vs-SparseCsr-adviseHru-covers-and-budget" testDenseVsSparseHruCoversAndBudget,
       Test.it "BackendSource-pushdown-HAVING-and-applyDelta-RelIvm" testBackendSourceAndApplyDeltaIvm,
       Test.it "Storage-edge-regressions" testStorageEdgeRegressions,
       Test.it "Audit-HRU-MOLAP-ROLAP-regressions" testAuditStorageHruRegressions]
end

structure CubeStorageHruMain = Main (struct val name = "cube/storage_hru" val tests = CubeStorageHruTest.tests end)
val () = CubeStorageHruMain.main ()
