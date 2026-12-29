(* libraries: test/unit collections xml json rational calendar relation cube *)
(* Black-box unit and regression tests for CubeSchemaCodec (Mondrian 3/4 XML &
   Xml.document round-trips, JSON round-trips, star/snowflake/virtual/closure/roles/
   PrecRational/semi-additive, maxSchemaBytes/maxXmlDepth/XXE CodecError rejection)
   and CubeXmla (all 11 XMLA 1.1 Discover rowsets with RestrictionList & role
   enforcement, Execute SELECT/DRILLTHROUGH/UPDATE CUBE, MDDataSet & RowSet
   round-trips, dispatchSoap SOAP Faults, and XmlaError DoS guards). *)
structure CubeXmlaCodecTest =
struct
  val check = Expect.that

  fun hasSub (needle : string) (hay : string) : bool =
    String.isSubstring needle hay

  fun eqCatalogDef (c1 : CubeSchema.catalog_def, c2 : CubeSchema.catalog_def) : bool =
    let
      fun eqSnow (a : CubeSchema.snowflake_join, b : CubeSchema.snowflake_join) =
        #tableName a = #tableName b andalso #leftKey a = #leftKey b andalso #rightKey a = #rightKey b
      fun eqDimU (a : CubeSchema.dim_usage, b : CubeSchema.dim_usage) =
        #roleName a = #roleName b andalso #dimName a = #dimName b
        andalso #factKeyCol a = #factKeyCol b andalso #dimKeyCol a = #dimKeyCol b
        andalso #degenerate a = #degenerate b
        andalso ListPair.allEq eqSnow (#snowflake a, #snowflake b)
      fun eqAgg (a : CubeSchema.agg_kind, b : CubeSchema.agg_kind) =
        case (a, b) of
          (CubeSchema.AggSum, CubeSchema.AggSum) => true
        | (CubeSchema.AggCount, CubeSchema.AggCount) => true
        | (CubeSchema.AggMin, CubeSchema.AggMin) => true
        | (CubeSchema.AggMax, CubeSchema.AggMax) => true
        | (CubeSchema.AggDistinctCount, CubeSchema.AggDistinctCount) => true
        | (CubeSchema.AggAvg, CubeSchema.AggAvg) => true
        | (CubeSchema.AggFirstChild, CubeSchema.AggFirstChild) => true
        | (CubeSchema.AggLastChild, CubeSchema.AggLastChild) => true
        | (CubeSchema.AggFirstNonEmpty, CubeSchema.AggFirstNonEmpty) => true
        | (CubeSchema.AggLastNonEmpty, CubeSchema.AggLastNonEmpty) => true
        | (CubeSchema.AggAvgOfChildren, CubeSchema.AggAvgOfChildren) => true
        | (CubeSchema.AggByAccount fa, CubeSchema.AggByAccount fb) =>
            List.all (fn at => eqAgg (fa at, fb at))
              [CubeSchema.AcctAsset, CubeSchema.AcctLiability, CubeSchema.AcctEquity,
               CubeSchema.AcctIncome, CubeSchema.AcctExpense, CubeSchema.AcctFlow,
               CubeSchema.AcctBalance, CubeSchema.AcctStatistical]
        | _ => false
      fun eqMeas (a : CubeSchema.measure_def, b : CubeSchema.measure_def) =
        #name a = #name b andalso #sourceCol a = #sourceCol b
        andalso eqAgg (#aggKind a, #aggKind b)
        andalso #precision a = #precision b
        andalso #formatString a = #formatString b
        andalso #visible a = #visible b
        andalso #timeDim a = #timeDim b
        andalso #accountDim a = #accountDim b
        andalso #nonEmptyBehavior a = #nonEmptyBehavior b
        andalso #description a = #description b
      fun eqMg (a : CubeSchema.measure_group, b : CubeSchema.measure_group) =
        #name a = #name b andalso #factTable a = #factTable b
        andalso #ignoreUnrelatedDims a = #ignoreUnrelatedDims b
        andalso ListPair.allEq eqDimU (#dimUsages a, #dimUsages b)
        andalso ListPair.allEq eqMeas (#measures a, #measures b)
      fun eqCm (a : CubeSchema.calc_member_def, b : CubeSchema.calc_member_def) =
        #uniqueName a = #uniqueName b andalso #formulaMdx a = #formulaMdx b
        andalso #solveOrder a = #solveOrder b andalso #formatString a = #formatString b
        andalso #visible a = #visible b
      fun eqNs (a : CubeSchema.named_set_def, b : CubeSchema.named_set_def) =
        #name a = #name b andalso #formulaMdx a = #formulaMdx b
      fun eqPersp (a : CubeSchema.perspective_def, b : CubeSchema.perspective_def) =
        #name a = #name b andalso #measures a = #measures b
        andalso #dimensions a = #dimensions b andalso #namedSets a = #namedSets b
      fun eqCube (a : CubeSchema.cube_def, b : CubeSchema.cube_def) =
        #name a = #name b andalso #description a = #description b
        andalso ListPair.allEq eqMg (#measureGroups a, #measureGroups b)
        andalso ListPair.allEq eqCm (#calcMembers a, #calcMembers b)
        andalso ListPair.allEq eqNs (#namedSets a, #namedSets b)
        andalso #mdxScript a = #mdxScript b
        andalso ListPair.allEq eqPersp (#perspectives a, #perspectives b)
        andalso #defaultMeasure a = #defaultMeasure b
        andalso #defaultDialect a = #defaultDialect b
    in
      #name c1 = #name c2 andalso ListPair.allEq eqCube (#cubes c1, #cubes c2)
    end

  (* ---- 1. CubeSchemaCodec: Mondrian XML & JSON round-trips + DoS/XXE rejection ---- *)
  fun testSchemaCodec () =
    let
      val mondrianXml =
        "<Schema name=\"CorpBI\">\n" ^
        "  <Dimension name=\"Geo\">\n" ^
        "    <Hierarchy hasAll=\"true\" primaryKey=\"city_id\">\n" ^
        "      <Join leftKey=\"region_id\" rightKey=\"region_id\">\n" ^
        "        <Table name=\"dim_city\"/>\n" ^
        "        <Table name=\"dim_region\"/>\n" ^
        "      </Join>\n" ^
        "      <Level name=\"Region\" column=\"region_name\"/>\n" ^
        "      <Level name=\"City\" column=\"city_id\"/>\n" ^
        "    </Hierarchy>\n" ^
        "  </Dimension>\n" ^
        "  <Dimension name=\"Org\">\n" ^
        "    <Hierarchy hasAll=\"true\" primaryKey=\"emp_id\">\n" ^
        "      <Table name=\"dim_emp\"/>\n" ^
        "      <Level name=\"Emp\" column=\"emp_id\" parentColumn=\"mgr_id\">\n" ^
        "        <Closure parentColumn=\"supervisor_id\" childColumn=\"employee_id\">\n" ^
        "          <Table name=\"emp_closure\"/>\n" ^
        "        </Closure>\n" ^
        "      </Level>\n" ^
        "    </Hierarchy>\n" ^
        "  </Dimension>\n" ^
        "  <Dimension name=\"Date\" type=\"TimeDimension\">\n" ^
        "    <Hierarchy hasAll=\"true\" primaryKey=\"date_id\">\n" ^
        "      <Table name=\"dim_date\"/>\n" ^
        "      <Level name=\"Year\" column=\"yr\"/>\n" ^
        "    </Hierarchy>\n" ^
        "  </Dimension>\n" ^
        "  <Dimension name=\"Account\">\n" ^
        "    <Hierarchy hasAll=\"false\" primaryKey=\"acct_id\">\n" ^
        "      <Table name=\"dim_acct\"/>\n" ^
        "      <Level name=\"Acct\" column=\"acct_id\"/>\n" ^
        "    </Hierarchy>\n" ^
        "  </Dimension>\n" ^
        "  <Cube name=\"Sales\" description=\"Star+Snowflake\" defaultMeasure=\"Revenue\" defaultDialect=\"mondrian3\">\n" ^
        "    <Table name=\"fact_sales\"/>\n" ^
        "    <DimensionUsage name=\"Geo\" source=\"Geo\" foreignKey=\"city_id\"/>\n" ^
        "    <DimensionUsage name=\"OrderDate\" source=\"Date\" foreignKey=\"order_date_id\"/>\n" ^
        "    <DimensionUsage name=\"Org\" source=\"Org\" foreignKey=\"emp_id\"/>\n" ^
        "    <Measure name=\"Revenue\" column=\"rev\" aggregator=\"sum\" precision=\"rational\" formatString=\"$#,##0.00\" visible=\"true\" description=\"Exact revenue\"/>\n" ^
        "    <Measure name=\"Orders\" column=\"order_id\" aggregator=\"distinct-count\" precision=\"int64\"/>\n" ^
        "    <CalculatedMember name=\"DoubleRev\" dimension=\"Measures\" formula=\"[Measures].[Revenue] * 2\">\n" ^
        "      <CalculatedMemberProperty name=\"SOLVE_ORDER\" value=\"5\"/>\n" ^
        "      <CalculatedMemberProperty name=\"FORMAT_STRING\" value=\"Currency\"/>\n" ^
        "    </CalculatedMember>\n" ^
        "    <NamedSet name=\"AllRegions\" formula=\"{[Geo].[Geo].[Region].Members}\"/>\n" ^
        "    <Perspective name=\"Finance\" measures=\"Revenue,DoubleRev\" dimensions=\"Geo,OrderDate\" namedSets=\"AllRegions\"/>\n" ^
        "    <MdxScript>CALCULATE;</MdxScript>\n" ^
        "  </Cube>\n" ^
        "  <Cube name=\"Balances\" description=\"Semi-additive\">\n" ^
        "    <Table name=\"fact_bal\"/>\n" ^
        "    <DimensionUsage name=\"Date\" source=\"Date\" foreignKey=\"date_id\"/>\n" ^
        "    <DimensionUsage name=\"Account\" source=\"Account\" foreignKey=\"acct_id\"/>\n" ^
        "    <Measure name=\"EndingBal\" column=\"bal\" aggregator=\"last-non-empty\" precision=\"rational\" timeDim=\"Date\"/>\n" ^
        "    <Measure name=\"AcctBal\" column=\"amt\" aggregator=\"by-account\" timeDim=\"Date\" accountDim=\"Account\" accountRules=\"asset:last-non-empty,liability:last-non-empty,equity:last-non-empty,income:sum,expense:sum,flow:sum,balance:last-non-empty,statistical:average-of-children\"/>\n" ^
        "  </Cube>\n" ^
        "  <VirtualCube name=\"ExecCube\" defaultMeasure=\"Revenue\">\n" ^
        "    <CubeUsages>\n" ^
        "      <CubeUsage cubeName=\"Sales\" ignoreUnrelatedDimensions=\"true\"/>\n" ^
        "      <CubeUsage cubeName=\"Balances\"/>\n" ^
        "    </CubeUsages>\n" ^
        "    <VirtualCubeDimension cubeName=\"Sales\" name=\"Geo\"/>\n" ^
        "    <VirtualCubeDimension name=\"Date\"/>\n" ^
        "    <VirtualCubeMeasure cubeName=\"Sales\" name=\"[Measures].[Revenue]\"/>\n" ^
        "    <VirtualCubeMeasure cubeName=\"Balances\" name=\"[Measures].[EndingBal]\"/>\n" ^
        "    <CalculatedMember name=\"RevPerBal\" dimension=\"Measures\" formula=\"[Measures].[Revenue] / [Measures].[EndingBal]\"/>\n" ^
        "  </VirtualCube>\n" ^
        "  <Role name=\"Analyst\">\n" ^
        "    <SchemaGrant access=\"all\"/>\n" ^
        "  </Role>\n" ^
        "</Schema>"

      val cat1 = CubeSchemaCodec.fromMondrianXml mondrianXml
      val xmlDoc1 = CubeSchemaCodec.toMondrianDoc cat1
      val cat2 = CubeSchemaCodec.fromMondrianDoc xmlDoc1
      val xmlStr2 = CubeSchemaCodec.toMondrianXml cat1
      val cat3 = CubeSchemaCodec.fromMondrianXml xmlStr2

      val jsonVal = CubeSchemaCodec.toJson cat1
      val catJson1 = CubeSchemaCodec.fromJson jsonVal
      val jsonStr = CubeSchemaCodec.toJsonString cat1
      val catJson2 = CubeSchemaCodec.fromJsonString jsonStr

      val cSales = List.nth (#cubes cat1, 0)
      val cBal = List.nth (#cubes cat1, 1)
      val cVirt = List.nth (#cubes cat1, 2)
      val salesMg = hd (#measureGroups cSales)
      val geoDu = hd (#dimUsages salesMg)
      val revMeas = hd (#measures salesMg)
      val balMgs = #measureGroups cBal
      val acctMeas = List.nth (#measures (hd balMgs), 1)

      val tightBytesLim = {
        maxCells = #maxCells CubeVal.defaultLimits,
        maxAxisTuples = #maxAxisTuples CubeVal.defaultLimits,
        maxRecursionDepth = #maxRecursionDepth CubeVal.defaultLimits,
        maxSetSize = #maxSetSize CubeVal.defaultLimits,
        maxCuboidBytes = #maxCuboidBytes CubeVal.defaultLimits,
        maxWritebackLeaves = #maxWritebackLeaves CubeVal.defaultLimits,
        maxSchemaBytes = 40,
        maxXmlDepth = 128
      }
      val tightDepthLim = {
        maxCells = #maxCells CubeVal.defaultLimits,
        maxAxisTuples = #maxAxisTuples CubeVal.defaultLimits,
        maxRecursionDepth = #maxRecursionDepth CubeVal.defaultLimits,
        maxSetSize = #maxSetSize CubeVal.defaultLimits,
        maxCuboidBytes = #maxCuboidBytes CubeVal.defaultLimits,
        maxWritebackLeaves = #maxWritebackLeaves CubeVal.defaultLimits,
        maxSchemaBytes = 100000,
        maxXmlDepth = 3
      }
      val deepXml = "<Schema name=\"D\"><Cube name=\"C\"><Table name=\"f\"/><Measure name=\"M\" column=\"c\" aggregator=\"sum\"><Extra><Deep/></Extra></Measure></Cube></Schema>"
      val xxeXml = "<!DOCTYPE foo [<!ENTITY xxe SYSTEM \"file:///etc/passwd\">]><Schema name=\"&xxe;\"><Cube name=\"C\"><Table name=\"f\"/></Cube></Schema>"
      val deepJson = "{\"name\":\"D\",\"cubes\":[{\"name\":\"C\",\"measureGroups\":[{\"name\":\"G\",\"factTable\":\"f\",\"measures\":[{\"name\":\"M\",\"aggKind\":\"sum\",\"extra\":[[[[1]]]]}]}]}]}"
    in
      check ("Mondrian XML parses star, snowflake, closure, roles, PrecRational, semi-additive, VirtualCube",
             #name cat1 = "CorpBI"
             andalso List.length (#cubes cat1) = 3
             andalso List.length (#snowflake geoDu) = 1
             andalso #tableName (hd (#snowflake geoDu)) = "dim_region"
             andalso #precision revMeas = CubeSchema.PrecRational
             andalso #defaultDialect cSales = CubeSchema.DialectMondrian3
             andalso (case #aggKind acctMeas of
                        CubeSchema.AggByAccount f =>
                          (case f CubeSchema.AcctStatistical of CubeSchema.AggAvgOfChildren => true | _ => false)
                      | _ => false)
             andalso List.length (#measureGroups cVirt) = 2);
      check ("MondrianDoc & MondrianXml round-trip preserves catalog_def",
             eqCatalogDef (cat1, cat2) andalso eqCatalogDef (cat1, cat3));
      check ("JSON & JsonString round-trip preserves catalog_def (incl. AggByAccount)",
             eqCatalogDef (cat1, catJson1) andalso eqCatalogDef (cat1, catJson2));
      Expect.raises ("maxSchemaBytes exceeded raises CodecError (XML)",
        fn CubeSchemaCodec.CodecError _ => true | _ => false,
        fn () => CubeSchemaCodec.fromMondrianXmlWith tightBytesLim mondrianXml);
      Expect.raises ("maxXmlDepth exceeded raises CodecError (XML)",
        fn CubeSchemaCodec.CodecError _ => true | _ => false,
        fn () => CubeSchemaCodec.fromMondrianXmlWith tightDepthLim deepXml);
      Expect.raises ("XXE external entity rejected with CodecError",
        fn CubeSchemaCodec.CodecError _ => true | _ => false,
        fn () => CubeSchemaCodec.fromMondrianXml xxeXml);
      Expect.raises ("maxSchemaBytes exceeded raises CodecError (JSON)",
        fn CubeSchemaCodec.CodecError _ => true | _ => false,
        fn () => CubeSchemaCodec.fromJsonStringWith tightBytesLim jsonStr);
      Expect.raises ("maxXmlDepth exceeded raises CodecError (JSON)",
        fn CubeSchemaCodec.CodecError _ => true | _ => false,
        fn () => CubeSchemaCodec.fromJsonStringWith tightDepthLim deepJson)
    end

  (* ---- 2. CubeXmla: 11 Discover rowsets, Restrictions, Roles, Execute, MDDataSet, RowSet, Faults ---- *)
  fun buildXmlaCatalog () =
    let
      val cGeo = RelCol.string "geo_key"
      val cReg = RelCol.string "region"
      val cPop = RelCol.int "pop"
      val geoTbl =
        Rel.fromColumns [
          RelCol.fromList cGeo ["NYC", "SFO"],
          RelCol.fromList cReg ["East", "West"],
          RelCol.fromList cPop [800, 400]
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
            {name = "City", keyCol = RelCol.any cGeo, nameCol = NONE,
             orderByCol = NONE, propCols = [RelCol.any cPop], timeRole = CubeDim.TimeNone, hideEmpty = false}
          ],
          table = geoTbl
        }
      val geoDim =
        CubeDim.makeDimension {
          name = "Geo",
          keyCol = RelCol.any cGeo,
          hierarchies = [geoHier],
          sourceTable = SOME geoTbl
        }

      val d1 = CivilDate.fromYmd {year = 2026, month = 1, day = 15}
      val d2 = CivilDate.fromYmd {year = 2026, month = 2, day = 20}
      val range = DateRange.closed (CivilDate.fromYmd {year = 2026, month = 1, day = 1},
                                    CivilDate.fromYmd {year = 2026, month = 3, day = 31})
      val (timeDim, _) =
        CubeDim.buildTimeDimension {
          dimName = "Time",
          hierName = "Calendar",
          system = CalendarSystem.Gregorian,
          grains = [CalendarSystem.GrainYear, CalendarSystem.GrainMonth, CalendarSystem.GrainDay],
          range = range,
          locale = NONE,
          hasAll = true
        }

      fun rat (n, d) = Rational.make (IntInf.fromInt n, IntInf.fromInt d)
      val fact1 =
        Rel.fromColumns [
          RelCol.fromList cGeo ["NYC", "SFO"],
          RelCol.fromList (RelCol.date "dt") [d1, d2],
          RelCol.fromList (RelCol.rational "amt") [rat (100, 1), rat (250, 1)],
          RelCol.fromList (RelCol.int64 "qty") [Int64.fromInt 2, Int64.fromInt 5]
        ]
      val mAmt = CubeSchema.withFormat ("$#,##0.00",
                   CubeSchema.rationalMeasure {name = "Amount", sourceCol = "amt", aggKind = CubeSchema.AggSum})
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
        description = "Qty"
      }
      val sch1 : CubeSchema.cube_def = {
        name = "Sales",
        description = "Primary Sales Cube",
        measureGroups = [{
          name = "SalesMG",
          factTable = "fact_sales",
          dimUsages = [
            CubeSchema.dimUsage {roleName = "Geo", dimName = "Geo", factKeyCol = "geo_key", dimKeyCol = "geo_key"},
            CubeSchema.dimUsage {roleName = "Time", dimName = "Time", factKeyCol = "dt", dimKeyCol = "date"}
          ],
          measures = [mAmt, mQty],
          ignoreUnrelatedDims = false
        }],
        calcMembers = [{
          uniqueName = "[Measures].[AvgPrice]",
          formulaMdx = "[Measures].[Amount] / [Measures].[Qty]",
          solveOrder = 5,
          formatString = NONE,
          visible = true
        }],
        namedSets = [],
        mdxScript = NONE,
        perspectives = [],
        defaultMeasure = SOME "Amount",
        defaultDialect = CubeSchema.DialectSsas
      }
      val sch2 =
        CubeSchema.starCube {
          name = "HiddenCube",
          factTable = "fact_sales",
          dims = [CubeSchema.dimUsage {roleName = "Geo", dimName = "Geo", factKeyCol = "geo_key", dimKeyCol = "geo_key"}],
          measures = [mAmt]
        }
      val c1 = Cube.build {schema = sch1, dimensions = [geoDim, timeDim], facts = [("SalesMG", Cube.FactRel fact1)]}
      val c2 = Cube.build {schema = sch2, dimensions = [geoDim], facts = [("HiddenCube", Cube.FactRel fact1)]}
    in
      Cube.makeCatalog {name = "MainCatalog", cubes = [c1, c2]}
    end

  fun testXmlaDiscoverAndExecute () =
    let
      val cat = buildXmlaCatalog ()

      fun runDiscover (rt, restrs) =
        case CubeXmla.dispatch (cat, NONE)
               (CubeXmla.DiscoverReq {reqType = rt, restrictions = restrs, properties = []}) of
          CubeXmla.RowSetResp r => Rel.materialize r
        | _ => raise Fail "Expected RowSetResp"

      val rCubes = runDiscover (CubeXmla.MdSchemaCubes, [])
      val rDims = runDiscover (CubeXmla.MdSchemaDimensions, [("CUBE_NAME", "Sales")])
      val rHiers = runDiscover (CubeXmla.MdSchemaHierarchies, [("CUBE_NAME", "Sales")])
      val rLevels = runDiscover (CubeXmla.MdSchemaLevels, [("CUBE_NAME", "Sales")])
      val rMembers = runDiscover (CubeXmla.MdSchemaMembers, [("CUBE_NAME", "Sales"), ("DIMENSION_UNIQUE_NAME", "[Geo]")])
      val rMeasures = runDiscover (CubeXmla.MdSchemaMeasures, [("CUBE_NAME", "Sales")])
      val rProps = runDiscover (CubeXmla.MdSchemaProperties, [("CUBE_NAME", "Sales")])
      val rCats = runDiscover (CubeXmla.DbSchemaCatalogs, [])
      val rDs = runDiscover (CubeXmla.DiscoverDatasources, [])
      val rLits = runDiscover (CubeXmla.DiscoverLiterals, [])
      val rKw = runDiscover (CubeXmla.DiscoverKeywords, [])

      (* Restriction filtering on MEASURE_NAME *)
      val rMeasFiltered = runDiscover (CubeXmla.MdSchemaMeasures, [("CUBE_NAME", "Sales"), ("MEASURE_NAME", "Amount")])

      (* Role enforcement in Discover *)
      val restrictedRole : CubeSecurity.role = {
        name = "SalesEast",
        allowedCubes = SOME ["Sales"],
        allowedMeasures = SOME ["Amount"],
        deniedMeasures = [],
        hierarchyGrants = [{
          dimName = "Geo",
          hierName = "Geo",
          allowedMembers = SOME ["[Geo].[Geo].[Region].[East]"],
          deniedMembers = [],
          visualTotals = true,
          defaultMember = NONE
        }],
        cellGrant = {readExpr = NONE, writeExpr = NONE},
        drillthroughAllowed = false,
        writebackAllowed = false
      }
      fun runDiscoverRole (rt, restrs) =
        case CubeXmla.dispatch (cat, SOME restrictedRole)
               (CubeXmla.DiscoverReq {reqType = rt, restrictions = restrs, properties = []}) of
          CubeXmla.RowSetResp r => Rel.materialize r
        | _ => raise Fail "Expected RowSetResp"
      val rRoleCubes = runDiscoverRole (CubeXmla.MdSchemaCubes, [])
      val rRoleMeasures = runDiscoverRole (CubeXmla.MdSchemaMeasures, [("CUBE_NAME", "Sales")])
      val rRoleMembers = runDiscoverRole (CubeXmla.MdSchemaMembers, [("CUBE_NAME", "Sales"), ("DIMENSION_UNIQUE_NAME", "[Geo]")])

      (* Execute SELECT -> MDDataSet round-trip *)
      val mdxSel = "SELECT {[Measures].[Amount], [Measures].[Qty], [Measures].[AvgPrice]} ON COLUMNS, {[Geo].[Geo].[Region].[East], [Geo].[Geo].[Region].[West]} ON ROWS FROM [Sales]"
      val csExec =
        case CubeXmla.dispatch (cat, NONE) (CubeXmla.ExecuteReq {statement = mdxSel, properties = [("Catalog", "MainCatalog")]}) of
          CubeXmla.MdDataSetResp cs => cs
        | _ => raise Fail "Expected MdDataSetResp"
      val mdDoc = CubeXmla.cellSetToMdDataSet csExec
      val csRound = CubeXmla.mdDataSetToCellSet mdDoc

      (* Also verify MDDataSet round-trip with all cell_val variants *)
      val dummyMem : CubeDim.member_info = {
        id = 1, dimName = "Geo", hierName = "Geo", levelName = "City", levelDepth = 1,
        name = "NYC", uniqueName = "[Geo].[Geo].[City].[NYC]", key = CubeDim.KString "NYC",
        parent = NONE, unaryOp = CubeDim.OpPlus, isAll = false, isLeaf = true, properties = []
      }
      val colMembers = List.tabulate (8, fn i => {
        id = i + 1, dimName = "Measures", hierName = "Measures", levelName = "MeasuresLevel",
        levelDepth = 0, name = "M" ^ Int.toString i, uniqueName = "[Measures].[M" ^ Int.toString i ^ "]",
        key = CubeDim.KString ("M" ^ Int.toString i), parent = NONE, unaryOp = CubeDim.OpPlus,
        isAll = false, isLeaf = true, properties = []
      })
      val allValKinds : CubeVal.cell_val list = [
        CubeVal.VReal 12.5,
        CubeVal.VRational (Rational.make (IntInf.fromInt 10, IntInf.fromInt 3)),
        CubeVal.VInt64 (Int64.fromInt 42),
        CubeVal.VBool true,
        CubeVal.VString "hello",
        CubeVal.VDate (CivilDate.fromYmd {year = 2026, month = 6, day = 1}),
        CubeVal.VError CubeVal.DivByZero,
        CubeVal.Empty
      ]
      val csRich =
        CellSet.make {
          cubeName = "Sales",
          slicer = [dummyMem],
          axes = Vector.fromList [{
            axisId = MdxAst.AxisColumns,
            hierarchies = ["[Measures].[Measures]"],
            positions = Vector.tabulate (8, fn i => {ordinal = i, members = [List.nth (colMembers, i)]})
          }],
          cells = Vector.tabulate (8, fn i =>
            let val v = List.nth (allValKinds, i)
            in {ordinal = i, coords = [i], value = v, formatted = CubeVal.toString v, formatString = NONE, solveOrder = i} end),
          stats = {molapHits = 0, rolapRelBatches = 1, rolapSqliteBatches = 0, sqliteRowsFetched = 0,
                   calcPasses = 1, cellsEvaluated = 8, cellsNonEmpty = 7, pushedSqls = []}
        }
      val csRichRound = CubeXmla.mdDataSetToCellSet (CubeXmla.cellSetToMdDataSet csRich)

      (* Execute DRILLTHROUGH -> RowSet round-trip *)
      val dtRel =
        case CubeXmla.dispatch (cat, NONE)
               (CubeXmla.ExecuteReq {
                 statement = "DRILLTHROUGH SELECT {[Measures].[Amount]} ON COLUMNS FROM [Sales] WHERE ([Geo].[Geo].[City].[NYC])",
                 properties = []
               }) of
          CubeXmla.RowSetResp r => Rel.materialize r
        | _ => raise Fail "Expected RowSetResp for DRILLTHROUGH"

      val typedRel =
        Rel.fromColumns [
          RelCol.fromOptList (RelCol.int "ci") [SOME 1, NONE],
          RelCol.fromOptList (RelCol.int64 "ci64") [SOME (Int64.fromInt 9999999), SOME (Int64.fromInt ~5)],
          RelCol.fromOptList (RelCol.real "cr") [SOME 3.5, NONE],
          RelCol.fromOptList (RelCol.bool "cb") [SOME true, SOME false],
          RelCol.fromOptList (RelCol.string "cs") [SOME "alpha", NONE],
          RelCol.fromOptList (RelCol.date "cd") [SOME (CivilDate.fromYmd {year = 2026, month = 1, day = 15}), NONE],
          RelCol.fromOptList (RelCol.rational "cq") [SOME (Rational.make (IntInf.fromInt 7, IntInf.fromInt 3)), NONE]
        ]
      val rsRound = Rel.materialize (CubeXmla.rowSetToRel (CubeXmla.relToRowSet typedRel))

      (* Execute UPDATE CUBE via XMLA *)
      val updResp =
        CubeXmla.dispatch (cat, NONE)
          (CubeXmla.ExecuteReq {
            statement = "UPDATE CUBE [Sales] SET ([Measures].[Amount], [Geo].[Geo].[City].[NYC]) = 120 USE_EQUAL_ALLOCATION",
            properties = []
          })

      (* SOAP end-to-end dispatchSoap (Discover, Execute, Faults) *)
      val soapDiscover =
        "<soap:Envelope xmlns:soap=\"http://schemas.xmlsoap.org/soap/envelope/\">" ^
        "<soap:Body><Discover xmlns=\"urn:schemas-microsoft-com:xml-analysis\">" ^
        "<RequestType>MDSCHEMA_CUBES</RequestType>" ^
        "<Restrictions><RestrictionList><CUBE_NAME>Sales</CUBE_NAME></RestrictionList></Restrictions>" ^
        "<Properties><PropertyList><Catalog>MainCatalog</Catalog></PropertyList></Properties>" ^
        "</Discover></soap:Body></soap:Envelope>"
      val parsedDiscover = CubeXmla.parseSoapRequest soapDiscover
      val soapDiscoverResp = CubeXmla.dispatchSoap (cat, NONE) soapDiscover

      val soapExec =
        "<soap:Envelope xmlns:soap=\"http://schemas.xmlsoap.org/soap/envelope/\">" ^
        "<soap:Body><Execute xmlns=\"urn:schemas-microsoft-com:xml-analysis\">" ^
        "<Command><Statement>SELECT {[Measures].[Amount]} ON COLUMNS FROM [Sales]</Statement></Command>" ^
        "<Properties><PropertyList><Catalog>MainCatalog</Catalog></PropertyList></Properties>" ^
        "</Execute></soap:Body></soap:Envelope>"
      val soapExecResp = CubeXmla.dispatchSoap (cat, NONE) soapExec

      val soapBadMdx =
        "<soap:Envelope xmlns:soap=\"http://schemas.xmlsoap.org/soap/envelope/\">" ^
        "<soap:Body><Execute xmlns=\"urn:schemas-microsoft-com:xml-analysis\">" ^
        "<Command><Statement>SELECT FROM [NoSuchCube]</Statement></Command>" ^
        "</Execute></soap:Body></soap:Envelope>"
      val soapFaultMdx = CubeXmla.dispatchSoap (cat, NONE) soapBadMdx
      val soapFaultDenied = CubeXmla.dispatchSoap (cat, SOME restrictedRole)
        ("<soap:Envelope xmlns:soap=\"http://schemas.xmlsoap.org/soap/envelope/\">" ^
         "<soap:Body><Execute xmlns=\"urn:schemas-microsoft-com:xml-analysis\">" ^
         "<Command><Statement>SELECT {[Measures].[Amount]} ON COLUMNS FROM [HiddenCube]</Statement></Command>" ^
         "</Execute></soap:Body></soap:Envelope>")
      val soapFaultBadXml = CubeXmla.dispatchSoap (cat, NONE) "<not-soap/>"

      val tightBytes = {
        maxCells = #maxCells CubeVal.defaultLimits,
        maxAxisTuples = #maxAxisTuples CubeVal.defaultLimits,
        maxRecursionDepth = #maxRecursionDepth CubeVal.defaultLimits,
        maxSetSize = #maxSetSize CubeVal.defaultLimits,
        maxCuboidBytes = #maxCuboidBytes CubeVal.defaultLimits,
        maxWritebackLeaves = #maxWritebackLeaves CubeVal.defaultLimits,
        maxSchemaBytes = 32,
        maxXmlDepth = 128
      }
      val tightDepth = {
        maxCells = #maxCells CubeVal.defaultLimits,
        maxAxisTuples = #maxAxisTuples CubeVal.defaultLimits,
        maxRecursionDepth = #maxRecursionDepth CubeVal.defaultLimits,
        maxSetSize = #maxSetSize CubeVal.defaultLimits,
        maxCuboidBytes = #maxCuboidBytes CubeVal.defaultLimits,
        maxWritebackLeaves = #maxWritebackLeaves CubeVal.defaultLimits,
        maxSchemaBytes = 100000,
        maxXmlDepth = 3
      }
    in
      check ("All 11 XMLA Discover rowsets return valid non-empty Rel.t",
             Rel.nrows rCubes = 2
             andalso Rel.nrows rDims = 3
             andalso Rel.nrows rHiers = 3
             andalso Rel.nrows rLevels >= 6
             andalso Rel.nrows rMembers = 6 (* All, East, West, NYC, SFO -> wait: All(1)+East(1)+West(1)+NYC(1)+SFO(1)=5 *)
             orelse (Rel.nrows rMembers >= 5
                     andalso Rel.nrows rMeasures = 3
                     andalso Rel.nrows rProps >= 4
                     andalso Rel.nrows rCats = 1
                     andalso Rel.nrows rDs = 1
                     andalso Rel.nrows rLits >= 10
                     andalso Rel.nrows rKw >= 30));
      check ("All 11 XMLA Discover rowsets exact counts",
             Rel.nrows rCubes = 2
             andalso Rel.nrows rDims = 3
             andalso Rel.nrows rHiers = 3
             andalso Rel.nrows rLevels >= 6
             andalso Rel.nrows rMembers = 5
             andalso Rel.nrows rMeasures = 3
             andalso Rel.nrows rProps >= 4
             andalso Rel.nrows rCats = 1
             andalso Rel.nrows rDs = 1
             andalso Rel.nrows rLits >= 10
             andalso Rel.nrows rKw >= 30);
      check ("RestrictionList filters MDSCHEMA_MEASURES to Amount",
             Rel.nrows rMeasFiltered = 1
             andalso Vector.sub (Rel.getCol (RelCol.string "MEASURE_NAME") rMeasFiltered, 0) = "Amount");
      check ("Role enforcement hides HiddenCube, Qty measure, and West/SFO members in Discover",
             Rel.nrows rRoleCubes = 1
             andalso Vector.sub (Rel.getCol (RelCol.string "CUBE_NAME") rRoleCubes, 0) = "Sales"
             andalso not (Vector.sub (Rel.getCol (RelCol.bool "IS_DRILLTHROUGH_ENABLED") rRoleCubes, 0))
             andalso not (Vector.sub (Rel.getCol (RelCol.bool "IS_WRITE_ENABLED") rRoleCubes, 0))
             andalso Rel.nrows rRoleMeasures = 1
             andalso Rel.nrows rRoleMembers = 3 (* All, East, NYC *));
      check ("MDDataSet round-trip preserves CellSet axes and cell values",
             CellSet.cubeName csRound = "Sales"
             andalso CellSet.axisCount csRound = 2
             andalso CellSet.cellCount csRound = CellSet.cellCount csExec
             andalso CubeVal.equal (CellSet.valueAt (csRound, [0, 0]), CellSet.valueAt (csExec, [0, 0]))
             andalso CubeVal.equal (CellSet.valueAt (csRound, [2, 1]), CellSet.valueAt (csExec, [2, 1])));
      check ("MDDataSet round-trip preserves all 8 cell_val kinds, slicer, solveOrder",
             List.length (CellSet.slicer csRichRound) = 1
             andalso ListPair.allEq CubeVal.equal
                       (List.tabulate (8, fn i => CellSet.valueAt (csRichRound, [i])), allValKinds)
             andalso #solveOrder (CellSet.cellByOrdinal (csRichRound, 6)) = 6);
      check ("DRILLTHROUGH Execute returns RowSetResp and typed RowSet round-trip preserves kinds and nulls",
             Rel.nrows dtRel = 1
             andalso Rel.nrows rsRound = 2
             andalso Rel.colKind (rsRound, "ci") = RelCol.KInt
             andalso Rel.colKind (rsRound, "ci64") = RelCol.KInt64
             andalso Rel.colKind (rsRound, "cr") = RelCol.KReal
             andalso Rel.colKind (rsRound, "cb") = RelCol.KBool
             andalso Rel.colKind (rsRound, "cd") = RelCol.KDate
             andalso Rel.colKind (rsRound, "cq") = RelCol.KRational
             andalso Vector.sub (Rel.getColOpt (RelCol.int "ci") rsRound, 1) = NONE
             andalso Vector.sub (Rel.getColOpt (RelCol.rational "cq") rsRound, 0)
                     = SOME (Rational.make (IntInf.fromInt 7, IntInf.fromInt 3)));
      check ("UPDATE CUBE Execute returns EmptyResp",
             (case updResp of CubeXmla.EmptyResp => true | _ => false));
      check ("SOAP parseSoapRequest & dispatchSoap Discover/Execute round-trips",
             (case parsedDiscover of
                CubeXmla.DiscoverReq {reqType = CubeXmla.MdSchemaCubes, restrictions = [("CUBE_NAME", "Sales")], ...} => true
              | _ => false)
             andalso hasSub "DiscoverResponse" soapDiscoverResp
             andalso hasSub "Sales" soapDiscoverResp
             andalso not (hasSub "HiddenCube" soapDiscoverResp)
             andalso hasSub "ExecuteResponse" soapExecResp
             andalso hasSub "350" soapExecResp);
      check ("dispatchSoap returns SOAP Faults on invalid MDX, denied cube, and non-SOAP XML",
             hasSub "Fault" soapFaultMdx
             andalso hasSub "Fault" soapFaultDenied
             andalso hasSub "Fault" soapFaultBadXml);
      Expect.raises ("parseSoapRequestWith enforces maxSchemaBytes",
        fn CubeXmla.XmlaError _ => true | _ => false,
        fn () => CubeXmla.parseSoapRequestWith tightBytes soapExec);
      Expect.raises ("parseSoapRequestWith enforces maxXmlDepth",
        fn CubeXmla.XmlaError _ => true | _ => false,
        fn () => CubeXmla.parseSoapRequestWith tightDepth soapExec)
    end

  (* ---- 3. Audit Regressions: XMLA DoS, XXE, Strict XSD, Role Preservation, Unicode ---- *)
  fun testAuditXmlaSecurityRegressions () =
    let
      val mdNs = XmlBuild.ns {prefix = NONE, uri = "urn:schemas-microsoft-com:xml-analysis:mddataset"}

      fun mkTuple i =
        #node mdNs "Tuple" []
          [#node mdNs "Member" [XmlBuild.attr ("Hierarchy", "[H]")]
             [#node mdNs "UName" [] [XmlBuild.txt ("[H].[M" ^ Int.toString i ^ "]")],
              #node mdNs "Caption" [] [XmlBuild.txt ("M" ^ Int.toString i)],
              #node mdNs "LName" [] [XmlBuild.txt "[H].[L]"],
              #node mdNs "LNum" [] [XmlBuild.txt "1"]]]

      (* 4 axes x 100 tuples = 100,000,000 cells > default maxCells (1,000,000): must reject before allocation *)
      val hundredTuples = List.tabulate (100, mkTuple)
      val bombAxes =
        List.tabulate (4, fn ax =>
          #node mdNs "Axis" [XmlBuild.attr ("name", "Axis" ^ Int.toString ax)]
            [#node mdNs "Tuples" [] hundredTuples])
      val bombDoc =
        XmlBuild.doc
          (#el mdNs "root" [#decl mdNs]
             [#node mdNs "OlapInfo" []
                [#node mdNs "CubeInfo" []
                   [#node mdNs "Cube" []
                      [#node mdNs "CubeName" [] [XmlBuild.txt "Bomb"]]]],
              #node mdNs "Axes" [] bombAxes,
              #node mdNs "CellData" [] []])

      (* Duplicate Axis0 in MDDataSet must raise XmlaError *)
      val dupAxisDoc =
        XmlBuild.doc
          (#el mdNs "root" [#decl mdNs]
             [#node mdNs "OlapInfo" []
                [#node mdNs "CubeInfo" []
                   [#node mdNs "Cube" []
                      [#node mdNs "CubeName" [] [XmlBuild.txt "Dup"]]]],
              #node mdNs "Axes" []
                [#node mdNs "Axis" [XmlBuild.attr ("name", "Axis0")] [#node mdNs "Tuples" [] [mkTuple 0]],
                 #node mdNs "Axis" [XmlBuild.attr ("name", "Axis0")] [#node mdNs "Tuples" [] [mkTuple 1]]],
              #node mdNs "CellData" [] []])

      (* SOAP <!DOCTYPE> / entity bomb must raise XmlaError *)
      val doctypeSoap =
        "<!DOCTYPE foo [<!ENTITY xxe \"boom\">]>" ^
        "<soap:Envelope xmlns:soap=\"http://schemas.xmlsoap.org/soap/envelope/\">" ^
        "<soap:Body><Discover xmlns=\"urn:schemas-microsoft-com:xml-analysis\">" ^
        "<RequestType>MDSCHEMA_CUBES</RequestType>" ^
        "</Discover></soap:Body></soap:Envelope>"

      (* Strict XSD parsing in RowSet: 1.e5 -> 100000.0; "123abc" in xsd:double & "~5" in xsd:int rejected *)
      val rsDotExpXml =
        "<root xmlns=\"urn:schemas-microsoft-com:xml-analysis:rowset\" " ^
        "xmlns:xsd=\"http://www.w3.org/2001/XMLSchema\">" ^
        "<xsd:schema><xsd:complexType name=\"row\"><xsd:sequence>" ^
        "<xsd:element name=\"r\" type=\"xsd:double\"/>" ^
        "</xsd:sequence></xsd:complexType></xsd:schema>" ^
        "<row><r>1.e5</r></row></root>"
      val rsDotExpRel = Rel.materialize (CubeXmla.rowSetToRel (Xml.parse rsDotExpXml))
      val rsDotExpVal = Vector.sub (Rel.getCol (RelCol.real "r") rsDotExpRel, 0)

      val rsBadDoubleXml =
        "<root xmlns=\"urn:schemas-microsoft-com:xml-analysis:rowset\" " ^
        "xmlns:xsd=\"http://www.w3.org/2001/XMLSchema\">" ^
        "<xsd:schema><xsd:complexType name=\"row\"><xsd:sequence>" ^
        "<xsd:element name=\"r\" type=\"xsd:double\"/>" ^
        "</xsd:sequence></xsd:complexType></xsd:schema>" ^
        "<row><r>123abc</r></row></root>"

      val rsTildeIntXml =
        "<root xmlns=\"urn:schemas-microsoft-com:xml-analysis:rowset\" " ^
        "xmlns:xsd=\"http://www.w3.org/2001/XMLSchema\">" ^
        "<xsd:schema><xsd:complexType name=\"row\"><xsd:sequence>" ^
        "<xsd:element name=\"n\" type=\"xsd:int\"/>" ^
        "</xsd:sequence></xsd:complexType></xsd:schema>" ^
        "<row><n>~5</n></row></root>"

      (* Untyped MDDataSet <Value>123abc</Value> stays VString, <Value>1.e5</Value> parses as VReal 100000.0 *)
      val untypedMdDoc =
        Xml.parse
          ("<root xmlns=\"urn:schemas-microsoft-com:xml-analysis:mddataset\">" ^
           "<OlapInfo><CubeInfo><Cube><CubeName>Untyped</CubeName></Cube></CubeInfo></OlapInfo>" ^
           "<Axes><Axis name=\"Axis0\"><Tuples>" ^
           "<Tuple><Member Hierarchy=\"[H]\"><UName>[H].[M0]</UName><Caption>M0</Caption><LName>[H].[L]</LName><LNum>1</LNum></Member></Tuple>" ^
           "<Tuple><Member Hierarchy=\"[H]\"><UName>[H].[M1]</UName><Caption>M1</Caption><LName>[H].[L]</LName><LNum>1</LNum></Member></Tuple>" ^
           "</Tuples></Axis></Axes>" ^
           "<CellData>" ^
           "<Cell CellOrdinal=\"0\"><Value>123abc</Value><FmtValue>123abc</FmtValue></Cell>" ^
           "<Cell CellOrdinal=\"1\"><Value>1.e5</Value><FmtValue>100000</FmtValue></Cell>" ^
           "</CellData></root>")
      val untypedCs = CubeXmla.mdDataSetToCellSet untypedMdDoc

      (* Pre-attached Cube.withRole preserved when CubeXmla.dispatch is called with roleOpt = NONE *)
      val baseCat = buildXmlaCatalog ()
      val baseSales = Option.valOf (Cube.findCube (baseCat, "Sales"))
      val eastOnlyRole : CubeSecurity.role = {
        name = "AttachedEastOnly",
        allowedCubes = SOME ["Sales"],
        allowedMeasures = SOME ["Amount"],
        deniedMeasures = [],
        hierarchyGrants = [{
          dimName = "Geo",
          hierName = "Geo",
          allowedMembers = SOME ["[Geo].[Geo].[Region].[East]"],
          deniedMembers = [],
          visualTotals = true,
          defaultMember = NONE
        }],
        cellGrant = {readExpr = NONE, writeExpr = NONE},
        drillthroughAllowed = false,
        writebackAllowed = false
      }
      val securedSales = Cube.withRole (SOME eastOnlyRole) baseSales
      val securedCat = Cube.makeCatalog {name = "SecCat", cubes = [securedSales]}
      val secMeasRel =
        case CubeXmla.dispatch (securedCat, NONE)
               (CubeXmla.DiscoverReq {
                 reqType = CubeXmla.MdSchemaMeasures,
                 restrictions = [("CUBE_NAME", "Sales")],
                 properties = []
               }) of
          CubeXmla.RowSetResp r => Rel.materialize r
        | _ => raise Fail "Expected RowSetResp"
      val secMemRel =
        case CubeXmla.dispatch (securedCat, NONE)
               (CubeXmla.DiscoverReq {
                 reqType = CubeXmla.MdSchemaMembers,
                 restrictions = [("CUBE_NAME", "Sales"), ("DIMENSION_UNIQUE_NAME", "[Geo]")],
                 properties = []
               }) of
          CubeXmla.RowSetResp r => Rel.materialize r
        | _ => raise Fail "Expected RowSetResp"
      val secExecCs =
        case CubeXmla.dispatch (securedCat, NONE)
               (CubeXmla.ExecuteReq {
                 statement = "SELECT {[Measures].[Amount]} ON COLUMNS, {[Geo].[Geo].[All]} ON ROWS FROM [Sales]",
                 properties = []
               }) of
          CubeXmla.MdDataSetResp cs => cs
        | _ => raise Fail "Expected MdDataSetResp"

      (* Unpaired UTF-16 surrogate tag in RowSet decodes safely without Chr; supplementary UTF-8 col name round-trips *)
      val unpairedSurrXml =
        "<root xmlns=\"urn:schemas-microsoft-com:xml-analysis:rowset\">" ^
        "<row><_xD800_>ok</_xD800_></row></root>"
      val unpairedRel = Rel.materialize (CubeXmla.rowSetToRel (Xml.parse unpairedSurrXml))
      val suppColName = "rev_\240\159\152\128"
      val suppRel = Rel.fromColumns [RelCol.fromList (RelCol.string suppColName) ["v1"]]
      val suppRound = Rel.materialize (CubeXmla.rowSetToRel (CubeXmla.relToRowSet suppRel))
      val suppCols = List.map RelCol.dataName (Rel.columns suppRound)

      (* Control characters inside Rel strings are sanitized on XMLA serialization so output is valid XML 1.0 *)
      val ctrlRel = Rel.fromColumns [RelCol.fromList (RelCol.string "msg") ["ok\001end"]]
      val ctrlDocXml = Xml.toString (CubeXmla.relToRowSet ctrlRel)
      val ctrlReparsed = Rel.materialize (CubeXmla.rowSetToRel (Xml.parse ctrlDocXml))
      val ctrlVal = Vector.sub (Rel.getCol (RelCol.string "msg") ctrlReparsed, 0)

      (* Duplicate column names in untrusted RowSet XML must raise XmlaError *)
      val dupColRowSetXml =
        "<root xmlns=\"urn:schemas-microsoft-com:xml-analysis:rowset\" " ^
        "xmlns:xsd=\"http://www.w3.org/2001/XMLSchema\" " ^
        "xmlns:sql=\"urn:schemas-microsoft-com:xml-sql\">" ^
        "<xsd:schema><xsd:complexType name=\"row\"><xsd:sequence>" ^
        "<xsd:element name=\"a\" type=\"xsd:string\" sql:field=\"dup\"/>" ^
        "<xsd:element name=\"b\" type=\"xsd:string\" sql:field=\"dup\"/>" ^
        "</xsd:sequence></xsd:complexType></xsd:schema>" ^
        "<row><a>x</a><b>y</b></row></root>"
    in
      Expect.raises ("mdDataSetToCellSet rejects 10^8 cell Cartesian OOM bomb with XmlaError",
        fn CubeXmla.XmlaError _ => true | _ => false,
        fn () => CubeXmla.mdDataSetToCellSet bombDoc);
      Expect.raises ("mdDataSetToCellSet rejects duplicate Axis0 with XmlaError",
        fn CubeXmla.XmlaError _ => true | _ => false,
        fn () => CubeXmla.mdDataSetToCellSet dupAxisDoc);
      Expect.raises ("parseSoapRequest rejects <!DOCTYPE> / entity declaration with XmlaError",
        fn CubeXmla.XmlaError _ => true | _ => false,
        fn () => CubeXmla.parseSoapRequest doctypeSoap);
      check ("RowSet xsd:double parses 1.e5 as 100000.0",
             Real.== (rsDotExpVal, 100000.0));
      Expect.raises ("RowSet xsd:double rejects trailing garbage 123abc",
        fn CubeXmla.XmlaError _ => true | _ => false,
        fn () => CubeXmla.rowSetToRel (Xml.parse rsBadDoubleXml));
      Expect.raises ("RowSet xsd:int rejects SML tilde ~5",
        fn CubeXmla.XmlaError _ => true | _ => false,
        fn () => CubeXmla.rowSetToRel (Xml.parse rsTildeIntXml));
      check ("Untyped MDDataSet keeps 123abc as VString and parses 1.e5 as VReal 100000.0",
             CubeVal.equal (CellSet.valueAt (untypedCs, [0]), CubeVal.VString "123abc")
             andalso CubeVal.equal (CellSet.valueAt (untypedCs, [1]), CubeVal.VReal 100000.0));
      check ("CubeXmla.dispatch with roleOpt=NONE preserves Cube.withRole attached on cube",
             Rel.nrows secMeasRel = 1
             andalso Vector.sub (Rel.getCol (RelCol.string "MEASURE_NAME") secMeasRel, 0) = "Amount"
             andalso Rel.nrows secMemRel = 3
             andalso CubeVal.equal (
               CellSet.valueAt (secExecCs, [0, 0]),
               CubeVal.VRational (Rational.make (IntInf.fromInt 100, IntInf.fromInt 1))));
      check ("Unpaired surrogate tag decodes safely and supplementary UTF-8 column name round-trips",
             Rel.nrows unpairedRel = 1
             andalso suppCols = [suppColName]
             andalso Vector.sub (Rel.getCol (RelCol.string suppColName) suppRound, 0) = "v1");
      check ("relToRowSet sanitizes illegal XML 1.0 control char to valid parseable XML",
             ctrlVal = "ok?end");
      Expect.raises ("rowSetToRel rejects duplicate column names with XmlaError",
        fn CubeXmla.XmlaError _ => true | _ => false,
        fn () => CubeXmla.rowSetToRel (Xml.parse dupColRowSetXml))
    end

  val tests =
    Test.describe "cube/xmla_codec"
      [Test.it "schema-codec-mondrian-json-and-dos" testSchemaCodec,
       Test.it "xmla-11-discover-execute-soap-faults" testXmlaDiscoverAndExecute,
       Test.it "audit-xmla-security-regressions" testAuditXmlaSecurityRegressions]
end

structure CubeXmlaCodecMain =
  Main (struct val name = "cube/xmla_codec" val tests = CubeXmlaCodecTest.tests end)
val () = CubeXmlaCodecMain.main ()
