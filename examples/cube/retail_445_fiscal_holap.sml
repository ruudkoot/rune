(* Standalone Rune-only example: Retail 4-4-5 Fiscal Calendar, SQLite Star Schema,
   HRU Cuboid Selection in ModeHolap, MDX Time Intelligence & DRILLTHROUGH.
   Demonstrates:
     1. lib/calendar FiscalRetail445 52/53-week Time dimension (CubeDim.buildTimeDimension)
     2. SQLite star schema population (RelSqlite.toTable) + FactSqlite pushdown
     3. Harinarayan-Rajaraman-Ullman greedy cuboid selection (Cube.materializeHru)
     4. MDX time intelligence: YTD, ParallelPeriod, LastPeriods (3-period moving avg), NON EMPTY
     5. HOLAP covering-cuboid routing + ROLAP SQLite pushdown + DRILLTHROUGH MAXROWS 10
     6. Stacked multi-level pivot tables via CubeFmt
   Supports optional --out DIR (or --out=DIR) and -h/--help. *)
structure Retail445FiscalHolapExample =
struct
  infix 1 |>
  fun x |> f = f x

  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("retail_445_fiscal_holap failed: " ^ msg)

  fun approx (a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= 1.0e~6 * Real.max (1.0, Real.max (Real.abs a, Real.abs b))

  fun cellApprox (v : CubeVal.cell_val, expected : real) : bool =
    case CubeVal.toRealOpt v of
      SOME r => approx (r, expected)
    | NONE => false

  fun ymd (y, m, d) = CivilDate.fromYmd {year = y, month = m, day = d}

  fun vecToList v = Vector.foldr (op ::) [] v

  fun cleanupFiles (dbPath : string) : unit =
    List.app (fn suf =>
      let val p = dbPath ^ suf
      in OS.FileSys.remove p handle OS.SysErr _ => ()
      end) ["", "-journal", "-wal", "-shm", "-subjournal"]

  fun withTempDir (f : string -> 'a) : 'a =
    let
      val base = OS.FileSys.tmpName ()
      val () = (OS.FileSys.remove base handle OS.SysErr _ => ())
      val () = OS.FileSys.mkDir base
      fun cleanup () =
        (let
           val ds = OS.FileSys.openDir base
           fun lp () =
             case OS.FileSys.readDir ds of
               NONE => ()
             | SOME nm =>
                 (if nm <> "." andalso nm <> ".." then
                    (OS.FileSys.remove (OS.Path.concat (base, nm))
                     handle OS.SysErr _ => ())
                  else ();
                  lp ())
           val () = (lp () handle ex => (OS.FileSys.closeDir ds; raise ex))
           val () = OS.FileSys.closeDir ds
         in
           OS.FileSys.rmDir base
         end)
        handle OS.SysErr _ => ()
    in
      (let val r = f base val () = cleanup () in r end)
      handle ex => (cleanup (); raise ex)
    end

  datatype cli_mode = Help | Run of string option

  fun parseArgs (args : string list) : cli_mode =
    let
      fun loop ([], outOpt) = Run outOpt
        | loop ("-h" :: _, _) = Help
        | loop ("--help" :: _, _) = Help
        | loop ("--out" :: dir :: rest, _) =
            if String.size dir = 0 then raise Fail "empty --out directory"
            else loop (rest, SOME dir)
        | loop (["--out"], _) = raise Fail "missing directory after --out"
        | loop (arg :: rest, outOpt) =
            if String.isPrefix "--out=" arg then
              let val dir = String.extract (arg, 6, NONE)
              in
                if String.size dir = 0 then raise Fail "empty --out directory"
                else loop (rest, SOME dir)
              end
            else raise Fail ("unknown argument: " ^ arg ^ " (use --out DIR or --help)")
    in
      loop (args, NONE)
    end

  fun ensureDir (dir : string) : unit =
    let
      val exists = (OS.FileSys.isDir dir handle OS.SysErr _ => false)
    in
      if exists then ()
      else
        let
          val parent = OS.Path.dir dir
          val () =
            if String.size parent > 0 andalso parent <> dir andalso parent <> "." andalso parent <> "/" then
              ensureDir parent
            else ()
        in
          OS.FileSys.mkDir dir
        end
    end

  fun withOutputDir (outOpt : string option, f : string -> 'a) : 'a =
    case outOpt of
      NONE => withTempDir f
    | SOME dir => (ensureDir dir; f dir)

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

  fun runExample (outOpt : string option) : unit =
    withOutputDir (outOpt, fn dir =>
      let
        (* 1. Retail FiscalRetail445 52/53-week Time Dimension via lib/calendar *)
        val retailSys =
          CalendarSystem.Fiscal (CalendarSystem.FiscalRetail445 {
            pattern = (4, 4, 5), endMonth = 1, lastWeekday = CivilDate.Sat
          })
        (* FY2025: 52 weeks (2024-01-28 .. 2025-01-25, 364 days)
           FY2026: 53 weeks (2025-01-26 .. 2026-01-31, 371 days) *)
        val (timeDim, timeRel) = CubeDim.buildTimeDimension {
          dimName = "Time",
          hierName = "Fiscal445",
          system = retailSys,
          grains = [CalendarSystem.GrainYear, CalendarSystem.GrainQuarter,
                    CalendarSystem.GrainMonth, CalendarSystem.GrainWeek,
                    CalendarSystem.GrainDay],
          range = DateRange.closed (ymd (2024, 1, 28), ymd (2026, 1, 31)),
          locale = NONE,
          hasAll = true
        }
        val hTime = CubeDim.defaultHierarchy timeDim
        val years = vecToList (CubeDim.levelMembers (hTime, 1))
        val () = need (List.length years = 2, "expected 2 fiscal years in 4-4-5 Time dimension")
        val fy25 = List.nth (years, 0)
        val fy26 = List.nth (years, 1)
        val fy25Weeks = vecToList (CubeDim.descendants (hTime, #id fy25, SOME 4))
        val fy26Weeks = vecToList (CubeDim.descendants (hTime, #id fy26, SOME 4))
        val () = need (List.length fy25Weeks = 52 andalso List.length fy26Weeks = 53,
                       "expected 52 weeks in FY2025 and 53 weeks in leap FY2026")

        (* 2. Store & Product Dimensions *)
        val cStoreId = RelCol.int "store_id"
        val cRegion = RelCol.string "region"
        val cDistrict = RelCol.string "district"
        val cStoreName = RelCol.string "store_name"
        val storeRel =
          Rel.fromColumns [
            RelCol.fromList cStoreId   [1, 2, 3, 4],
            RelCol.fromList cRegion    ["East", "East", "West", "West"],
            RelCol.fromList cDistrict  ["Northeast", "MidAtlantic", "Pacific", "Mountain"],
            RelCol.fromList cStoreName ["Boston-01", "Newark-02", "Seattle-03", "Denver-04"]
          ]
        val storeHier = CubeDim.buildBalanced {
          dimName = "Store", hierName = "Store", hasAll = true, allCaption = "All",
          levels = [
            {name = "Region", keyCol = RelCol.any cRegion, nameCol = NONE, orderByCol = NONE,
             propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false},
            {name = "District", keyCol = RelCol.any cDistrict, nameCol = NONE, orderByCol = NONE,
             propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false},
            {name = "Store", keyCol = RelCol.any cStoreId, nameCol = SOME (RelCol.any cStoreName),
             orderByCol = NONE, propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}
          ],
          table = storeRel
        }
        val storeDim = CubeDim.makeDimension {
          name = "Store", keyCol = RelCol.any cStoreId,
          hierarchies = [storeHier], sourceTable = SOME storeRel
        }

        val cSkuId = RelCol.int "sku_id"
        val cDept = RelCol.string "dept"
        val cCat = RelCol.string "category"
        val cSkuName = RelCol.string "sku_name"
        val prodRel =
          Rel.fromColumns [
            RelCol.fromList cSkuId   [101, 102, 201, 202],
            RelCol.fromList cDept    ["Apparel", "Apparel", "Home", "Home"],
            RelCol.fromList cCat     ["Outerwear", "Footwear", "Kitchen", "Bedding"],
            RelCol.fromList cSkuName ["Parka", "TrailBoot", "EspressoMaker", "DownQuilt"]
          ]
        val prodHier = CubeDim.buildBalanced {
          dimName = "Product", hierName = "Product", hasAll = true, allCaption = "All",
          levels = [
            {name = "Department", keyCol = RelCol.any cDept, nameCol = NONE, orderByCol = NONE,
             propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false},
            {name = "Category", keyCol = RelCol.any cCat, nameCol = NONE, orderByCol = NONE,
             propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false},
            {name = "Sku", keyCol = RelCol.any cSkuId, nameCol = SOME (RelCol.any cSkuName),
             orderByCol = NONE, propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}
          ],
          table = prodRel
        }
        val prodDim = CubeDim.makeDimension {
          name = "Product", keyCol = RelCol.any cSkuId,
          hierarchies = [prodHier], sourceTable = SOME prodRel
        }

        (* 3. Fact Dataset across FY2025 P01..P04 and FY2026 P01..P04 + W53 *)
        val cFDate = RelCol.date "date"
        val cFStore = RelCol.int "store_id"
        val cFSku = RelCol.int "sku_id"
        val cFNetSales = RelCol.real "net_sales"
        val cFCost = RelCol.real "cost"
        val cFUnits = RelCol.int64 "units"

        (* Build a deterministic set of retail transactions across fiscal periods:
           - FY2025 P01..P04 (East & West) so ParallelPeriod(..., 1, ...) has prior-year baselines
           - FY2026 P01..P04 (East & West) + FY2026 W53 (leap week) *)
        val fy25MonthDates = [
          (* 2025-P01: 2024-01-28 .. 2024-02-24 *)
          ymd (2024, 2, 3), ymd (2024, 2, 10),
          (* 2025-P02: 2024-02-25 .. 2024-03-23 *)
          ymd (2024, 3, 2), ymd (2024, 3, 9),
          (* 2025-P03: 2024-03-24 .. 2024-04-27 *)
          ymd (2024, 4, 6), ymd (2024, 4, 13),
          (* 2025-P04: 2024-04-28 .. 2024-05-25 *)
          ymd (2024, 5, 4), ymd (2024, 5, 11)
        ]
        val fy26MonthDates = [
          (* 2026-P01: 2025-01-26 .. 2025-02-22 *)
          ymd (2025, 2, 1), ymd (2025, 2, 8),
          (* 2026-P02: 2025-02-23 .. 2025-03-22 *)
          ymd (2025, 3, 1), ymd (2025, 3, 8),
          (* 2026-P03: 2025-03-23 .. 2025-04-26 *)
          ymd (2025, 4, 5), ymd (2025, 4, 12),
          (* 2026-P04: 2025-04-27 .. 2025-05-24 *)
          ymd (2025, 5, 3), ymd (2025, 5, 10)
        ]

        (* Verify our sample dates fall into expected 4-4-5 fiscal months *)
        val () =
          let
            fun chk (d, expectedName) =
              case CubeDim.memberByKey (hTime, SOME 5, CubeDim.KDate d) of
                NONE => raise Fail ("missing date " ^ CalendarFormat.toIsoDate d)
              | SOME dayM =>
                  let
                    val ancs = CubeDim.ancestors (hTime, #id dayM)
                    val mNames = List.map (fn id => #name (CubeDim.memberById (hTime, id))) ancs
                  in
                    need (List.exists (fn s => s = expectedName) mNames,
                          "date " ^ CalendarFormat.toIsoDate d ^ " did not map to " ^ expectedName)
                  end
          in
            chk (ymd (2024, 2, 3), "2025-P01");
            chk (ymd (2024, 3, 2), "2025-P02");
            chk (ymd (2024, 4, 6), "2025-P03");
            chk (ymd (2024, 5, 4), "2025-P04");
            chk (ymd (2025, 2, 1), "2026-P01");
            chk (ymd (2025, 3, 1), "2026-P02");
            chk (ymd (2025, 4, 5), "2026-P03");
            chk (ymd (2025, 5, 3), "2026-P04");
            chk (ymd (2026, 1, 28), "2026-W53")
          end

        (* Generate 4 rows per date (4 stores x 4 SKUs cycled) + 4 rows in 2026-W53 *)
        fun buildFactRows () =
          let
            val stores = [1, 2, 3, 4]
            val skus = [101, 102, 201, 202]
            fun mkForYear (dates : CivilDate.t list, baseScale : real, isFy26 : bool) =
              let
                fun stepDate (_, [], acc) = List.rev acc
                  | stepDate (dIdx, d :: ds, acc) =
                      let
                        val pIdx = (dIdx div 2) + 1 (* Period 1..4 *)
                        val storePairs = ListPair.zip (stores, skus)
                        val rowsHere =
                          List.map (fn (st, sk) =>
                            let
                              (* East stores (1, 2) on FY2025: 100*pIdx per row -> P1=200, P2=400, P3=600, P4=800 per date pair?
                                 Let's make clean exact round numbers!
                                 FY2025 East per period (2 dates x 2 East stores = 4 rows):
                                   base = 100.0 * real pIdx -> 400, 800, 1200, 1600
                                 FY2026 East per period:
                                   base = 125.0 * real pIdx -> 500, 1000, 1500, 2000 *)
                              val mult = if st <= 2 then 1.0 else 0.8
                              val amt = baseScale * Real.fromInt pIdx * mult
                              val cst = amt * 0.6
                              val qty = Int64.fromInt (pIdx * (if isFy26 then 5 else 4) * (if st <= 2 then 2 else 1))
                            in
                              (d, st, sk, amt, cst, qty)
                            end) storePairs
                      in
                        stepDate (dIdx + 1, ds, List.revAppend (rowsHere, acc))
                      end
              in
                stepDate (0, dates, [])
              end
            val fy25Rows = mkForYear (fy25MonthDates, 100.0, false)
            val fy26Rows = mkForYear (fy26MonthDates, 125.0, true)
            val w53Rows = [
              (ymd (2026, 1, 28), 1, 101, 300.0, 180.0, Int64.fromInt 12),
              (ymd (2026, 1, 29), 2, 102, 200.0, 120.0, Int64.fromInt 8),
              (ymd (2026, 1, 30), 3, 201, 250.0, 150.0, Int64.fromInt 10),
              (ymd (2026, 1, 31), 4, 202, 150.0,  90.0, Int64.fromInt 6)
            ]
          in
            fy25Rows @ fy26Rows @ w53Rows
          end

        val allFactRows = buildFactRows ()
        val nFacts = List.length allFactRows
        val factRel =
          Rel.fromColumns [
            RelCol.fromList cFDate (List.map #1 allFactRows),
            RelCol.fromList cFStore (List.map #2 allFactRows),
            RelCol.fromList cFSku (List.map #3 allFactRows),
            RelCol.fromList cFNetSales (List.map #4 allFactRows),
            RelCol.fromList cFCost (List.map #5 allFactRows),
            RelCol.fromList cFUnits (List.map #6 allFactRows)
          ]

        (* 4. Populate SQLite Star Schema (dim_time, dim_store, dim_product, fact_retail_sales) *)
        val dbPath = OS.Path.concat (dir, "retail_445.db")
        val () = cleanupFiles dbPath

        val () =
          Sqlite.withDb dbPath (fn db =>
            let
              val () = RelSqlite.toTable (db, "dim_time", timeRel)
              val () = RelSqlite.toTable (db, "dim_store", storeRel)
              val () = RelSqlite.toTable (db, "dim_product", prodRel)
              val () = RelSqlite.toTable (db, "fact_retail_sales", factRel)
              val () = Sqlite.exec (db, "CREATE INDEX idx_fact_date ON fact_retail_sales(date)")

              val factCols = [
                RelCol.any cFDate, RelCol.any cFStore, RelCol.any cFSku,
                RelCol.any cFNetSales, RelCol.any cFCost, RelCol.any cFUnits
              ]

              val schema : CubeSchema.cube_def = {
                name = "RetailSales",
                description = "Retail 4-4-5 Fiscal Sales Star Schema",
                measureGroups = [{
                  name = "SalesMG",
                  factTable = "fact_retail_sales",
                  dimUsages = [
                    CubeSchema.dimUsage {roleName = "Time", dimName = "Time", factKeyCol = "date", dimKeyCol = "date"},
                    CubeSchema.dimUsage {roleName = "Store", dimName = "Store", factKeyCol = "store_id", dimKeyCol = "store_id"},
                    CubeSchema.dimUsage {roleName = "Product", dimName = "Product", factKeyCol = "sku_id", dimKeyCol = "sku_id"}
                  ],
                  measures = [
                    CubeSchema.withFormat ("$#,##0.00",
                      CubeSchema.measure {name = "NetSales", sourceCol = "net_sales", aggKind = CubeSchema.AggSum}),
                    CubeSchema.withFormat ("$#,##0.00",
                      CubeSchema.measure {name = "Cost", sourceCol = "cost", aggKind = CubeSchema.AggSum}),
                    {name = "Units", sourceCol = "units", aggKind = CubeSchema.AggSum,
                     precision = CubeSchema.PrecInt64, formatString = SOME "#,##0",
                     visible = true, timeDim = NONE, accountDim = NONE,
                     nonEmptyBehavior = [], description = "Units sold"}
                  ],
                  ignoreUnrelatedDims = false
                }],
                calcMembers = [
                  {uniqueName = "[Measures].[GrossMargin]",
                   formulaMdx = "[Measures].[NetSales] - [Measures].[Cost]",
                   solveOrder = 5, formatString = SOME "$#,##0.00", visible = true},
                  {uniqueName = "[Measures].[MarginPct]",
                   formulaMdx = "([Measures].[NetSales] - [Measures].[Cost]) / [Measures].[NetSales]",
                   solveOrder = 10, formatString = SOME "0.0%", visible = true}
                ],
                namedSets = [],
                mdxScript = NONE,
                perspectives = [],
                defaultMeasure = SOME "NetSales",
                defaultDialect = CubeSchema.DialectSsas
              }

              val baseCube =
                Cube.buildWithOptions {
                  mode = CubeStore.ModeHolap,
                  dialect = CubeSchema.DialectSsas,
                  limits = CubeVal.defaultLimits,
                  autoAdviseCuboids = false,
                  maxAutoCuboids = 0,
                  denseThreshold = 0.25
                } {
                  schema = schema,
                  dimensions = [timeDim, storeDim, prodDim],
                  facts = [("SalesMG", Cube.FactSqlite {
                    db = db,
                    table = "fact_retail_sales",
                    cols = factCols
                  })]
                }

              (* 5. HRU Cuboid Selection (Cube.materializeHru) in ModeHolap *)
              val (holapCube, hruPlan) =
                Cube.materializeHru {
                  measureGroup = "SalesMG",
                  budgetBytes = 256 * 1024,
                  maxCuboids = 3,
                  workload = SOME [
                    [("Time", 3), ("Store", 1)],
                    [("Time", 2), ("Store", 1), ("Product", 1)]
                  ]
                } baseCube
              val cStats = Cube.cuboidStats holapCube
              val () = need (#estimatedBytes hruPlan <= 256 * 1024
                             andalso not (List.null (#selected hruPlan))
                             andalso List.length cStats >= 1,
                             "materializeHru should materialize at least 1 cuboid within budget")

              (* 6. Query 1 (HOLAP covering-cuboid hit): 2026-Q1 by Store Region *)
              val qCovering =
                "SELECT NON EMPTY {[Measures].[NetSales], [Measures].[Units], [Measures].[MarginPct]} ON COLUMNS, "
                ^ "NON EMPTY {[Store].[Store].[Region].Members} ON ROWS "
                ^ "FROM [RetailSales] WHERE ([Time].[Fiscal445].[2026-Q1])"
              val planCovering = Cube.planMdx holapCube qCovering
              val csCovering = Cube.executeMdx holapCube qCovering
              val csCoveringRolap = Cube.executeMdx (Cube.withMode CubeStore.ModeRolap holapCube) qCovering
              val stCovering = CellSet.stats csCovering
              val () = need (CubePlan.usesMolapCuboid planCovering andalso #molapHits stCovering >= 1,
                             "expected ModeHolap covering cuboid hit for 2026-Q1 x Store.Region")
              val () = need (cellSetsEqual (csCovering, csCoveringRolap),
                             "HOLAP vs ROLAP mismatch on covering query")

              (* 7. Query 2: MDX Time Intelligence (YTD, ParallelPeriod, LastPeriods 3-period moving avg, NON EMPTY) *)
              val qTimeIntel =
                "WITH "
                ^ "MEMBER [Measures].[YTD_Sales] AS Sum(YTD([Time].[Fiscal445].CurrentMember), [Measures].[NetSales]), FORMAT_STRING = \"$#,##0.00\" "
                ^ "MEMBER [Measures].[PY_Sales] AS (ParallelPeriod([Time].[Fiscal445].[Year], 1, [Time].[Fiscal445].CurrentMember), [Measures].[NetSales]), FORMAT_STRING = \"$#,##0.00\" "
                ^ "MEMBER [Measures].[YoY_Growth] AS ([Measures].[NetSales] - [Measures].[PY_Sales]) / [Measures].[PY_Sales], FORMAT_STRING = \"0.0%\" "
                ^ "MEMBER [Measures].[MA3_Sales] AS Avg(LastPeriods(3, [Time].[Fiscal445].CurrentMember), [Measures].[NetSales]), FORMAT_STRING = \"$#,##0.00\" "
                ^ "SELECT NON EMPTY {[Measures].[NetSales], [Measures].[YTD_Sales], [Measures].[PY_Sales], [Measures].[YoY_Growth], [Measures].[MA3_Sales]} ON COLUMNS, "
                ^ "NON EMPTY {[Time].[Fiscal445].[2026-P01], [Time].[Fiscal445].[2026-P02], [Time].[Fiscal445].[2026-P03], [Time].[Fiscal445].[2026-P04]} ON ROWS "
                ^ "FROM [RetailSales] WHERE ([Store].[Store].[Region].[East])"

              val csTimeHolap = Cube.executeMdx holapCube qTimeIntel
              val csTimeRolap = Cube.executeMdx (Cube.withMode CubeStore.ModeRolap holapCube) qTimeIntel
              val () = need (cellSetsEqual (csTimeHolap, csTimeRolap),
                             "HOLAP vs ROLAP mismatch on 4-4-5 time-intelligence query")

              (* Hand-verified East FY2026 P01..P04 NetSales = 500, 1000, 1500, 2000;
                 FY2025 P01..P04 = 400, 800, 1200, 1600 -> YoY growth = +25%;
                 YTD at P03 = 500 + 1000 + 1500 = 3000; YTD at P04 = 5000;
                 3-period moving avg at P04 = (1000 + 1500 + 2000)/3 = 1500 *)
              val () = need (cellApprox (CellSet.valueAt (csTimeHolap, [0, 0]), 500.0)
                             andalso cellApprox (CellSet.valueAt (csTimeHolap, [0, 2]), 1500.0)
                             andalso cellApprox (CellSet.valueAt (csTimeHolap, [1, 2]), 3000.0)
                             andalso cellApprox (CellSet.valueAt (csTimeHolap, [1, 3]), 5000.0)
                             andalso cellApprox (CellSet.valueAt (csTimeHolap, [2, 2]), 1200.0)
                             andalso cellApprox (CellSet.valueAt (csTimeHolap, [3, 2]), 0.25)
                             andalso cellApprox (CellSet.valueAt (csTimeHolap, [4, 3]), 1500.0),
                             "4-4-5 time intelligence values mismatch")

              (* 8. Uncovered fine-grain query in ModeHolap: falls through to SQLite pushdown *)
              val qFineWeek =
                "SELECT NON EMPTY {[Measures].[NetSales], [Measures].[GrossMargin]} ON COLUMNS, "
                ^ "NON EMPTY CrossJoin({[Store].[Store].[Store].&[1], [Store].[Store].[Store].&[2], [Store].[Store].[Store].&[3], [Store].[Store].[Store].&[4]}, {[Time].[Fiscal445].[2026-W53]}) ON ROWS "
                ^ "FROM [RetailSales]"
              val csFine = Cube.executeMdx holapCube qFineWeek
              val stFine = CellSet.stats csFine
              val () = need (#rolapSqliteBatches stFine >= 1
                             andalso not (List.null (#pushedSqls stFine))
                             andalso #sqliteRowsFetched stFine < nFacts,
                             "expected selective SQLite pushdown on uncovered W53 leaf query")
              (* W53 store totals: 300, 200, 250, 150 *)
              val () = need (cellApprox (CellSet.valueAt (csFine, [0, 0]), 300.0)
                             andalso cellApprox (CellSet.valueAt (csFine, [0, 1]), 200.0)
                             andalso cellApprox (CellSet.valueAt (csFine, [0, 2]), 250.0)
                             andalso cellApprox (CellSet.valueAt (csFine, [0, 3]), 150.0),
                             "FY2026-W53 leap week store totals mismatch")

              (* 9. Stacked 2-level column pivot: Store Region x Measures over Product Department *)
              val csStacked =
                Cube.executeMdx holapCube
                  "SELECT CrossJoin({[Store].[Store].[Region].[East], [Store].[Store].[Region].[West]}, {[Measures].[NetSales], [Measures].[MarginPct]}) ON COLUMNS, {[Product].[Product].[All], [Product].[Product].[Department].Members} ON ROWS FROM [RetailSales] WHERE ([Time].[Fiscal445].[2026-Q1])"

              (* 10. DRILLTHROUGH MAXROWS 10 *)
              val dtRel =
                Cube.drillthroughMdx holapCube
                  "DRILLTHROUGH MAXROWS 10 SELECT {[Measures].[NetSales]} ON COLUMNS FROM [RetailSales] WHERE ([Time].[Fiscal445].[2026-P01], [Store].[Store].[Region].[East])"
              val () = need (Rel.nrows dtRel > 0 andalso Rel.nrows dtRel <= 10
                             andalso Rel.hasCol (dtRel, "net_sales")
                             andalso Rel.hasCol (dtRel, "store_id"),
                             "DRILLTHROUGH MAXROWS 10 returned unexpected shape")

              val summaryTxt = CubeFmt.cubeSummaryToString holapCube
              val timePivotTxt = CubeFmt.cellSetToString csTimeHolap
              val stackedPivotTxt = CubeFmt.cellSetToString csStacked
              val () = need (String.size summaryTxt > 0
                             andalso String.isSubstring "YTD_Sales" timePivotTxt
                             andalso String.isSubstring "East" stackedPivotTxt,
                             "CubeFmt output missing expected labels")

              val () =
                print ("Retail 4-4-5 Fiscal HOLAP Example\n" ^
                       "  FY2025 weeks=" ^ Int.toString (List.length fy25Weeks) ^
                       ", FY2026 weeks=" ^ Int.toString (List.length fy26Weeks) ^ " (53-week leap year)\n" ^
                       "  HRU selected cuboids=" ^ Int.toString (List.length (#selected hruPlan)) ^
                       ", estBytes=" ^ Int.toString (#estimatedBytes hruPlan) ^
                       ", estSpeedup=" ^ Real.fmt (StringCvt.FIX (SOME 2)) (#estimatedSpeedup hruPlan) ^ "x\n" ^
                       "  Covering query molapHits=" ^ Int.toString (#molapHits stCovering) ^
                       "; W53 uncovered fallback sqliteRowsFetched=" ^
                       Int.toString (#sqliteRowsFetched stFine) ^ "/" ^ Int.toString nFacts ^ "\n" ^
                       "  DRILLTHROUGH MAXROWS 10 rows=" ^ Int.toString (Rel.nrows dtRel) ^ "\n\n" ^
                       summaryTxt ^ "\n" ^
                       timePivotTxt ^ "\n" ^
                       stackedPivotTxt ^ "\n")
            in
              ()
            end)

        val () =
          case outOpt of
            NONE => cleanupFiles dbPath
          | SOME d => print ("  saved SQLite star database: " ^ d ^ "/retail_445.db\n")
      in
        ()
      end)

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: retail_445_fiscal_holap [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = Retail445FiscalHolapExample.main ()
