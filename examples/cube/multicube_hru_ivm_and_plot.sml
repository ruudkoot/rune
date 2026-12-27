(* Standalone Rune-only example: Virtual Multi-Cube (Sales + Inventory),
   HRU Cuboid Selection, RelIvm Streaming Delta Refresh, XMLA 1.1 MDDataSet
   Export, and CellSet.toRel -> lib/plot (SVG 2 & PNG).
   Demonstrates:
     1. Virtual multi-cube over conformed Time, Product, and Store dimensions
     2. Cube.materializeHru in ModeHolap
     3. Cube.applyDelta (RelIvm DBSP O(|delta|) refresh) == Cube.refresh == ModeRolap
     4. CubeXmla.cellSetToMdDataSet + CubeXmla.dispatchSoap (pure SOAP 1.1 XMLA)
     5. CellSet.toRel piped into lib/plot (Plot.groupedBar + Plot.bar) ->
        SvgDraw.fromDraw (SvgValidate.validate Svg.Svg2) + Png.encode
     6. Self-cleaning temp directory by default (0 CLI args) or --out DIR / --help *)
structure MulticubeHruIvmAndPlotExample =
struct
  infix 1 |>
  fun x |> f = f x

  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("multicube_hru_ivm_and_plot failed: " ^ msg)

  fun approx (a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= 1.0e~6 * Real.max (1.0, Real.max (Real.abs a, Real.abs b))

  fun cellApprox (v : CubeVal.cell_val, expected : real) : bool =
    case CubeVal.toRealOpt v of
      SOME r => approx (r, expected)
    | NONE => false

  fun ymd (y, m, d) = CivilDate.fromYmd {year = y, month = m, day = d}

  fun vecToList v = Vector.foldr (op ::) [] v

  fun readAllBytes (path : string) : Word8Vector.vector option =
    let
      val ins = BinIO.openIn path
      fun lp acc =
        let val chunk = BinIO.inputN (ins, 65536)
        in
          if Word8Vector.length chunk = 0 then Word8Vector.concat (List.rev acc)
          else lp (chunk :: acc)
        end
      val bytes = lp [] handle ex => (BinIO.closeIn ins; raise ex)
      val () = BinIO.closeIn ins
    in
      SOME bytes
    end
    handle IO.Io _ => NONE

  fun writeBytes (path : string, bytes : Word8Vector.vector) : unit =
    let
      val outs = BinIO.openOut path
      val () = (BinIO.output (outs, bytes); BinIO.closeOut outs)
               handle ex => (BinIO.closeOut outs; raise ex)
    in () end

  fun writeText (path : string, text : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, text); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in () end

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

  fun loadBook () : FontBook.t =
    let
      val paths = ["/usr/share/texmf/fonts/opentype/public/lm/lmroman10-regular.otf"]
      fun addIf (p, b) =
        case readAllBytes p of
          NONE => b
        | SOME bytes =>
            (FontBook.addFontBytes (b, bytes)
             handle OpenType.OpenTypeError _ => b)
    in
      List.foldl addIf (FontBook.default ()) paths
    end

  fun memberInt (x : int, xs : int list) : bool =
    List.exists (fn y => y = x) xs

  fun uniqueSvgTagIds (sc : Draw.scene) : Draw.scene =
    let
      val seen : int list ref = ref []
      val nextFrag = ref 100000
      fun freshId (orig : int) : int =
        if not (memberInt (orig, !seen)) then
          (seen := orig :: !seen; orig)
        else
          let val k = !nextFrag in nextFrag := k + 1; k end
      fun walk (n : Draw.node) : Draw.node =
        case n of
          Draw.Tagged {id, role, child} =>
            Draw.Tagged {id = freshId id, role = role, child = walk child}
        | Draw.Group ns => Draw.Group (List.map walk ns)
        | Draw.Transform (m, c) => Draw.Transform (m, walk c)
        | Draw.Clip {contours, rule, child} =>
            Draw.Clip {contours = contours, rule = rule, child = walk child}
        | Draw.Mask {mode, mask, child} =>
            Draw.Mask {mode = mode, mask = walk mask, child = walk child}
        | Draw.Opacity (a, c) => Draw.Opacity (a, walk c)
        | Draw.Blend (bm, c) => Draw.Blend (bm, walk c)
        | Draw.DropShadow {dxPt, dyPt, blurRadiusPt, color, child} =>
            Draw.DropShadow {
              dxPt = dxPt, dyPt = dyPt, blurRadiusPt = blurRadiusPt,
              color = color, child = walk child
            }
        | leaf => leaf
    in
      {
        widthPt = #widthPt sc,
        heightPt = #heightPt sc,
        background = #background sc,
        root = walk (#root sc)
      }
    end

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

  fun groupedBarsFromRel (r : Rel.t, catColName : string, serColName : string)
                         : (string * (string * real) list) list =
    let
      val m = Rel.materialize r
      val nr = Rel.nrows m
      val cCat = RelCol.string catColName
      val cSer = RelCol.string serColName
      val cVal = RelCol.real "value"
      val cats = Rel.getCol cCat m
      val sers = Rel.getCol cSer m
      val vals = Rel.getColOpt cVal m

      fun addEntry (cat : string, ser : string, v : real, acc) =
        case acc of
          [] => [(cat, [(ser, v)])]
        | (c, entries) :: rest =>
            if c = cat then (c, entries @ [(ser, v)]) :: rest
            else (c, entries) :: addEntry (cat, ser, v, rest)

      fun loop (i, acc) =
        if i >= nr then acc
        else
          let
            val cat = Vector.sub (cats, i)
            val ser = Vector.sub (sers, i)
            val v = Option.getOpt (Vector.sub (vals, i), 0.0)
          in
            loop (i + 1, addEntry (cat, ser, v, acc))
          end
    in
      loop (0, [])
    end

  fun barsFromRel (r : Rel.t, catColName : string) : (string * real) list =
    let
      val m = Rel.materialize r
      val nr = Rel.nrows m
      val cCat = RelCol.string catColName
      val cVal = RelCol.real "value"
      val cats = Rel.getCol cCat m
      val vals = Rel.getColOpt cVal m
    in
      List.tabulate (nr, fn i =>
        (Vector.sub (cats, i), Option.getOpt (Vector.sub (vals, i), 0.0)))
    end

  fun runExample (outOpt : string option) : unit =
    withOutputDir (outOpt, fn dir =>
      let
        (* 1. Conformed Dimensions: Time (Q1 2026), Product, Store *)
        val (timeDim, _) = CubeDim.buildTimeDimension {
          dimName = "Time",
          hierName = "Calendar",
          system = CalendarSystem.Gregorian,
          grains = [CalendarSystem.GrainYear, CalendarSystem.GrainQuarter,
                    CalendarSystem.GrainMonth, CalendarSystem.GrainDay],
          range = DateRange.closed (ymd (2026, 1, 1), ymd (2026, 3, 31)),
          locale = NONE,
          hasAll = true
        }

        val cProdId = RelCol.int "prod_id"
        val cCat = RelCol.string "category"
        val cSku = RelCol.string "sku"
        val prodRel =
          Rel.fromColumns [
            RelCol.fromList cProdId [1, 2, 3, 4],
            RelCol.fromList cCat    ["Electronics", "Electronics", "Home", "Home"],
            RelCol.fromList cSku    ["Laptop", "Phone", "Blender", "Lamp"]
          ]
        val prodHier = CubeDim.buildBalanced {
          dimName = "Product", hierName = "Product", hasAll = true, allCaption = "All",
          levels = [
            {name = "Category", keyCol = RelCol.any cCat, nameCol = NONE, orderByCol = NONE,
             propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false},
            {name = "Sku", keyCol = RelCol.any cProdId, nameCol = SOME (RelCol.any cSku),
             orderByCol = NONE, propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}
          ],
          table = prodRel
        }
        val prodDim = CubeDim.makeDimension {
          name = "Product", keyCol = RelCol.any cProdId,
          hierarchies = [prodHier], sourceTable = SOME prodRel
        }

        val cStoreId = RelCol.int "store_id"
        val cReg = RelCol.string "region"
        val cStore = RelCol.string "store"
        val storeRel =
          Rel.fromColumns [
            RelCol.fromList cStoreId [10, 11, 20, 21],
            RelCol.fromList cReg     ["East", "East", "West", "West"],
            RelCol.fromList cStore   ["NYC", "BOS", "SFO", "SEA"]
          ]
        val storeHier = CubeDim.buildBalanced {
          dimName = "Store", hierName = "Store", hasAll = true, allCaption = "All",
          levels = [
            {name = "Region", keyCol = RelCol.any cReg, nameCol = NONE, orderByCol = NONE,
             propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false},
            {name = "Store", keyCol = RelCol.any cStoreId, nameCol = SOME (RelCol.any cStore),
             orderByCol = NONE, propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}
          ],
          table = storeRel
        }
        val storeDim = CubeDim.makeDimension {
          name = "Store", keyCol = RelCol.any cStoreId,
          hierarchies = [storeHier], sourceTable = SOME storeRel
        }

        (* 2. Virtual Multi-Cube Facts: SalesMG + InventoryMG *)
        val cDate = RelCol.date "date"
        val cSalesRev = RelCol.real "sales_rev"
        val cUnits = RelCol.int64 "units"
        val cOnHand = RelCol.real "on_hand"
        val cHoldCost = RelCol.real "hold_cost"

        val dJan = ymd (2026, 1, 15)
        val dFeb = ymd (2026, 2, 15)
        val dMar = ymd (2026, 3, 15)

        val salesRows = [
          (* Electronics: East vs West across Jan, Feb, Mar *)
          (dJan, 1, 10, 4200.0, Int64.fromInt 4),
          (dJan, 2, 11, 2600.0, Int64.fromInt 5),
          (dJan, 1, 20, 3100.0, Int64.fromInt 3),
          (dJan, 3, 10, 1400.0, Int64.fromInt 10),
          (dJan, 4, 21, 1200.0, Int64.fromInt 12),

          (dFeb, 1, 10, 4800.0, Int64.fromInt 5),
          (dFeb, 2, 20, 3300.0, Int64.fromInt 6),
          (dFeb, 3, 11, 1800.0, Int64.fromInt 12),
          (dFeb, 4, 21, 1600.0, Int64.fromInt 16),

          (dMar, 1, 10, 5500.0, Int64.fromInt 6),
          (dMar, 2, 11, 3000.0, Int64.fromInt 6),
          (dMar, 1, 20, 3900.0, Int64.fromInt 4),
          (dMar, 3, 10, 2100.0, Int64.fromInt 15),
          (dMar, 4, 20, 1900.0, Int64.fromInt 18)
        ]

        val salesFactRel =
          Rel.fromColumns [
            RelCol.fromList cDate (List.map #1 salesRows),
            RelCol.fromList cProdId (List.map #2 salesRows),
            RelCol.fromList cStoreId (List.map #3 salesRows),
            RelCol.fromList cSalesRev (List.map #4 salesRows),
            RelCol.fromList cUnits (List.map #5 salesRows)
          ]

        val invRows = [
          (dJan, 1, 10, 2400.0, 120.0),
          (dJan, 2, 20, 1800.0, 90.0),
          (dJan, 3, 10, 950.0,  45.0),
          (dJan, 4, 21, 850.0,  40.0),
          (dFeb, 1, 10, 2100.0, 105.0),
          (dFeb, 2, 20, 1600.0, 80.0),
          (dFeb, 3, 10, 1100.0, 55.0),
          (dFeb, 4, 21, 900.0,  45.0),
          (dMar, 1, 10, 2600.0, 130.0),
          (dMar, 2, 20, 1950.0, 95.0),
          (dMar, 3, 10, 1250.0, 60.0),
          (dMar, 4, 21, 1050.0, 50.0)
        ]

        val invFactRel =
          Rel.fromColumns [
            RelCol.fromList cDate (List.map #1 invRows),
            RelCol.fromList cProdId (List.map #2 invRows),
            RelCol.fromList cStoreId (List.map #3 invRows),
            RelCol.fromList cOnHand (List.map #4 invRows),
            RelCol.fromList cHoldCost (List.map #5 invRows)
          ]

        val conformedUsages = [
          CubeSchema.dimUsage {roleName = "Time", dimName = "Time", factKeyCol = "date", dimKeyCol = "date"},
          CubeSchema.dimUsage {roleName = "Product", dimName = "Product", factKeyCol = "prod_id", dimKeyCol = "prod_id"},
          CubeSchema.dimUsage {roleName = "Store", dimName = "Store", factKeyCol = "store_id", dimKeyCol = "store_id"}
        ]

        val schema = CubeSchema.virtualCube {
          name = "OpsMultiCube",
          measureGroups = [
            {name = "SalesMG",
             factTable = "fact_sales",
             dimUsages = conformedUsages,
             measures = [
               CubeSchema.withFormat ("$#,##0",
                 CubeSchema.measure {name = "SalesRev", sourceCol = "sales_rev", aggKind = CubeSchema.AggSum}),
               {name = "UnitsSold", sourceCol = "units", aggKind = CubeSchema.AggSum,
                precision = CubeSchema.PrecInt64, formatString = SOME "#,##0",
                visible = true, timeDim = NONE, accountDim = NONE,
                nonEmptyBehavior = [], description = "Units sold"}
             ],
             ignoreUnrelatedDims = false},
            {name = "InventoryMG",
             factTable = "fact_inventory",
             dimUsages = conformedUsages,
             measures = [
               CubeSchema.withFormat ("$#,##0",
                 CubeSchema.withTimeDim ("Time",
                   CubeSchema.measure {name = "OnHand", sourceCol = "on_hand", aggKind = CubeSchema.AggLastNonEmpty})),
               CubeSchema.withFormat ("$#,##0",
                 CubeSchema.measure {name = "HoldingCost", sourceCol = "hold_cost", aggKind = CubeSchema.AggSum})
             ],
             ignoreUnrelatedDims = false}
          ],
          calcMembers = [
            {uniqueName = "[Measures].[SalesToStock]",
             formulaMdx = "[Measures].[SalesRev] / [Measures].[OnHand]",
             solveOrder = 5, formatString = SOME "0.00", visible = true}
          ],
          namedSets = []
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
            dimensions = [timeDim, prodDim, storeDim],
            facts = [("SalesMG", Cube.FactRel salesFactRel),
                     ("InventoryMG", Cube.FactRel invFactRel)]
          }

        (* 3. HRU Cuboid Selection (Cube.materializeHru) *)
        val (hruCube, hruPlan) =
          Cube.materializeHru {
            measureGroup = "SalesMG",
            budgetBytes = 128 * 1024,
            maxCuboids = 4,
            workload = SOME [
              [("Product", 1), ("Store", 1), ("Time", 2)],
              [("Time", 3)]
            ]
          } baseCube
        val () = need (not (List.null (#selected hruPlan)) andalso #estimatedBytes hruPlan <= 128 * 1024,
                       "HRU advisor selected no cuboids or exceeded budget")

        (* 4. Stream a Delta Batch via Cube.applyDelta (RelIvm) *)
        (* Cancel one Jan Laptop/NYC sale (-4200.0), insert new Feb/Mar Electronics & Home sales *)
        val delRel =
          Rel.fromColumns [
            RelCol.fromList cDate [dJan],
            RelCol.fromList cProdId [1],
            RelCol.fromList cStoreId [10],
            RelCol.fromList cSalesRev [4200.0],
            RelCol.fromList cUnits [Int64.fromInt 4]
          ]
        val insRel =
          Rel.fromColumns [
            RelCol.fromList cDate [dJan, dFeb, dMar],
            RelCol.fromList cProdId [1, 3, 4],
            RelCol.fromList cStoreId [10, 20, 11],
            RelCol.fromList cSalesRev [5000.0, 2200.0, 1500.0],
            RelCol.fromList cUnits [Int64.fromInt 5, Int64.fromInt 16, Int64.fromInt 15]
          ]

        val deltaCube = Cube.applyDelta {
          measureGroup = "SalesMG",
          insertions = insRel,
          deletions = delRel
        } hruCube
        val refreshedCube = Cube.refresh deltaCube
        val statsAfterIvm = Cube.cuboidStats deltaCube
        val () = need (List.exists (fn s => #refreshes s > 0) statsAfterIvm,
                       "expected RelIvm delta refresh counter > 0 on materialized cuboids")

        (* Query 1: Category x Region Q1 Sales + Virtual Inventory check *)
        val qCatReg =
          "SELECT {[Store].[Store].[Region].Members} ON COLUMNS, "
          ^ "{[Product].[Product].[Category].Members} ON ROWS "
          ^ "FROM [OpsMultiCube] WHERE ([Time].[Calendar].[2026-Q1], [Measures].[SalesRev])"
        val csCatReg = Cube.executeMdx deltaCube qCatReg
        val csCatRegRef = Cube.executeMdx refreshedCube qCatReg
        val csCatRegRolap = Cube.executeMdx (Cube.withMode CubeStore.ModeRolap deltaCube) qCatReg
        val () = need (cellSetsEqual (csCatReg, csCatRegRef) andalso cellSetsEqual (csCatReg, csCatRegRolap),
                       "applyDelta (RelIvm) vs refresh vs ROLAP mismatch")

        (* Query 2: Monthly Sales trend *)
        val qMonthly =
          "SELECT {[Measures].[SalesRev]} ON COLUMNS, "
          ^ "{[Time].[Calendar].[2026-01], [Time].[Calendar].[2026-02], [Time].[Calendar].[2026-03]} ON ROWS "
          ^ "FROM [OpsMultiCube]"
        val csMonthly = Cube.executeMdx deltaCube qMonthly

        (* Query 3: Multi-cube virtual combination (SalesRev + OnHand + SalesToStock) *)
        val qVirtual =
          "SELECT {[Measures].[SalesRev], [Measures].[UnitsSold], [Measures].[OnHand], [Measures].[SalesToStock]} ON COLUMNS, "
          ^ "{[Product].[Product].[Category].Members} ON ROWS "
          ^ "FROM [OpsMultiCube] WHERE ([Time].[Calendar].[2026-Q1])"
        val csVirtual = Cube.executeMdx deltaCube qVirtual

        (* Verify Electronics East Q1 Sales after IVM:
           Base Electronics East: 4200 + 2600 + 4800 + 5500 + 3000 = 20100;
           Delta on Electronics East: -4200 + 5000 = +800 -> 20900 *)
        val () = need (cellApprox (CellSet.valueAt (csCatReg, [0, 0]), 20900.0),
                       "Electronics East post-IVM sales mismatch")
        (* Verify OnHand is semi-additive LastNonEmpty (Mar ending): 2600+1950+1250+1050 = 6850 *)
        val () = need (cellApprox (CellSet.valueAt (csVirtual, [2, 0]), 4550.0)
                       andalso cellApprox (CellSet.valueAt (csVirtual, [2, 1]), 2300.0),
                       "Inventory OnHand LastNonEmpty mismatch")

        (* 5. SOAP XMLA 1.1 MDDataSet Export & Dispatch *)
        val mdDoc = CubeXmla.cellSetToMdDataSet csCatReg
        val mdXmlStr = Xml.toString mdDoc
        val csRoundTrip = CubeXmla.mdDataSetToCellSet mdDoc
        val () = need (String.isSubstring "urn:schemas-microsoft-com:xml-analysis:mddataset" mdXmlStr
                       andalso String.isSubstring "CellData" mdXmlStr
                       andalso cellSetsEqual (csCatReg, csRoundTrip),
                       "XMLA MDDataSet round-trip mismatch")

        val catalog = Cube.makeCatalog {name = "OpsBI", cubes = [deltaCube]}
        val soapReq =
          "<soap:Envelope xmlns:soap=\"http://schemas.xmlsoap.org/soap/envelope/\">" ^
          "<soap:Body><Execute xmlns=\"urn:schemas-microsoft-com:xml-analysis\">" ^
          "<Command><Statement>" ^
          "SELECT {[Measures].[SalesRev], [Measures].[OnHand]} ON COLUMNS, " ^
          "{[Product].[Product].[Category].Members} ON ROWS FROM [OpsMultiCube]" ^
          "</Statement></Command>" ^
          "<Properties><PropertyList><Catalog>OpsBI</Catalog></PropertyList></Properties>" ^
          "</Execute></soap:Body></soap:Envelope>"
        val soapResp = CubeXmla.dispatchSoap (catalog, NONE) soapReq
        val () = need (String.isSubstring "ExecuteResponse" soapResp
                       andalso String.isSubstring "CellData" soapResp
                       andalso not (String.isSubstring "Fault" soapResp),
                       "SOAP XMLA Execute failed")

        (* 6. Pipe CellSet.toRel into lib/plot (groupedBar + bar) -> SVG 2 & PNG *)
        val relCatReg = CellSet.toRel csCatReg
        val relMonthly = CellSet.toRel csMonthly
        val () = need (Rel.hasCol (relCatReg, "[Product].[Product]")
                       andalso Rel.hasCol (relCatReg, "[Store].[Store]")
                       andalso Rel.hasCol (relCatReg, "value"),
                       "CellSet.toRel missing expected hierarchy/value columns")

        val groupedData = groupedBarsFromRel (relCatReg, "[Product].[Product]", "[Store].[Store]")
        val monthlyData = barsFromRel (relMonthly, "[Time].[Calendar]")

        val book = loadBook ()
        val theme = PlotTheme.publication
        val cTeal = Vector.sub (ColorPalette.okabeIto, 2)

        val panel1 =
          Plot.single (
            Plot.withTheme theme (
              Plot.withSizePt (310.0, 210.0) (
                Plot.withTitle "Q1 Sales by Category & Region (Post-IVM)" (
                  Plot.withXLabel "Product Category" (
                    Plot.withYLabel "Sales ($)" (
                      Plot.withLegend Plot.LegendTopRight (
                        Plot.plot2d [Plot.groupedBar groupedData])))))))

        val panel2 =
          Plot.single (
            Plot.withTheme theme (
              Plot.withSizePt (310.0, 210.0) (
                Plot.withTitle "Monthly Sales Trend (2026-Q1)" (
                  Plot.withXLabel "Month" (
                    Plot.withYLabel "Sales ($)" (
                      Plot.plot2d [
                        Plot.withColor cTeal (Plot.bar monthlyData)
                      ]))))))

        val figure = Plot.grid {rows = 1, cols = 2, gapPt = 16.0} [panel1, panel2]
        val cf = Plot.compile book figure
        val () = need (Vector.length (#panels2d cf) = 2, "expected 2 plot panels")

        val rasterImg = Plot.toImage (book, {dpi = 72.0, supersample = 1}) figure
        val imgW = Image.width rasterImg
        val imgH = Image.height rasterImg
        val pngBytes = Png.encode rasterImg
        val pngHdr = Png.inspectHeader pngBytes
        val () = need (#width pngHdr = imgW andalso #height pngHdr = imgH
                       andalso Word8Vector.length pngBytes > 0,
                       "PNG encoding/header mismatch")

        val drawScene = Plot.toDraw book figure
        val svgDoc = SvgDraw.fromDraw (uniqueSvgTagIds drawScene)
        val svgDiags = SvgValidate.validate Svg.Svg2 svgDoc
        val () = need (SvgValidate.isValid Svg.Svg2 svgDoc andalso List.null svgDiags,
                       "SVG 2 validation failed")
        val svgText = Svg.toString svgDoc

        val pPng = OS.Path.concat (dir, "multicube_ivm.png")
        val pSvg = OS.Path.concat (dir, "multicube_ivm.svg")
        val () = writeBytes (pPng, pngBytes)
        val () = writeText (pSvg, svgText)

        val () =
          print ("Virtual Multi-Cube, HRU, RelIvm, XMLA & Plot Example\n" ^
                 "  HRU cuboids selected=" ^ Int.toString (List.length (#selected hruPlan)) ^
                 ", estBytes=" ^ Int.toString (#estimatedBytes hruPlan) ^ "\n" ^
                 "  RelIvm delta applied; XMLA MDDataSet bytes=" ^ Int.toString (String.size mdXmlStr) ^
                 ", SOAP Execute bytes=" ^ Int.toString (String.size soapResp) ^ "\n" ^
                 "  Plot artifacts: png=" ^ Int.toString imgW ^ "x" ^ Int.toString imgH ^
                 " (" ^ Int.toString (Word8Vector.length pngBytes) ^ "B)" ^
                 " svg2=" ^ Int.toString (String.size svgText) ^ "B (diags=0)\n\n" ^
                 CubeFmt.cellSetToString csVirtual ^ "\n")

        val () =
          case outOpt of
            NONE => ()
          | SOME d => print ("  saved: " ^ d ^ " (multicube_ivm.{png,svg})\n")
      in
        ()
      end)

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: multicube_hru_ivm_and_plot [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = MulticubeHruIvmAndPlotExample.main ()
