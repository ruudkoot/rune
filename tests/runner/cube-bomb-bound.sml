(* M14 capped-heap bomb-resistance proof: verifies all six lib/cube adversarial
   bomb classes and 100k-row FactSqlite HOLAP/ROLAP selective pushdown +
   DRILLTHROUGH pass cleanly inside a hard 16 MiB VM heap cap
   (--heap-size 16777216 --heap-limit 16777216) without OOM or stack overflow:
     1. mdx-cycle-and-recursion: mutual cycle (A=B+1, B=A+1 -> #CYCLE!),
        500-deep Lag/PrevMember recursion -> #LIMIT!, 500-deep MDX nesting ->
        MdxParse.SyntaxError
     2. cartesian-crossjoin-bomb: 6-way CrossJoin > 10^8 virtual tuples in
        DialectSsas & DialectMondrian3 + tight maxAxisTuples / maxCells -> clean
        Cube.CubeError before materialization
     3. parent-child-cycle-and-deep-tree: self-loop, 3-node cycle, and
        2,000-deep chain -> rejected with CubeDim.DimError in O(N) memory
     4. mondrian-xml-and-xmla-soap-bomb: 500-deep nested XML/SOAP, oversized
        payloads (maxSchemaBytes), and XXE entity bomb -> clean CodecError /
        XmlaError before DOM blowup
     5. hru-budget-and-writeback-bomb: CubeStore.materializeCuboid exceeding
        budgetBytes -> StoreError; CubeWriteback.allocate & updateCubeMdx >
        maxWritebackLeaves -> WritebackError; adviseHru stays within budget
     6. sqlite-100k-holap-pushdown: 100,000-row SQLite star schema queried with
        selective multi-level MDX SELECT (< 100 SQLite rows pulled),
        DRILLTHROUGH MAXROWS 20, and covered HOLAP cuboid -> maxLive < 5.00 MiB *)
structure CubeBombBound =
struct
  val repeatStr = BombHarness.repeatStr

  fun sampleLiveBytes () : int =
    (Runtime.collect (); #live (Runtime.stats ()))

  fun raisesCubeErr (f : unit -> 'a) : bool =
    BombHarness.expectReject {name = "cube-error", run = f, isExpected = fn Cube.CubeError _ => true | _ => false}

  fun raisesSyntaxErr (f : unit -> 'a) : bool =
    BombHarness.expectReject {name = "mdx-syntax-error", run = f, isExpected = fn MdxParse.SyntaxError _ => true | _ => false}

  fun raisesDimErr (f : unit -> 'a) : bool =
    BombHarness.expectReject {name = "cube-dim-error", run = f, isExpected = fn CubeDim.DimError _ => true | _ => false}

  fun raisesCodecErr (f : unit -> 'a) : bool =
    BombHarness.expectReject {name = "cube-codec-error", run = f, isExpected = fn CubeSchemaCodec.CodecError _ => true | _ => false}

  fun raisesXmlaErr (f : unit -> 'a) : bool =
    BombHarness.expectReject {name = "cube-xmla-error", run = f, isExpected = fn CubeXmla.XmlaError _ => true | _ => false}

  fun raisesStoreErr (f : unit -> 'a) : bool =
    BombHarness.expectReject {name = "cube-store-error", run = f, isExpected = fn CubeStore.StoreError _ => true | _ => false}

  fun raisesWritebackErr (f : unit -> 'a) : bool =
    BombHarness.expectReject {name = "cube-writeback-error", run = f, isExpected = fn CubeWriteback.WritebackError _ => true | _ => false}

  fun withLimits (override : {maxCells : int option, maxAxisTuples : int option,
                              maxRecursionDepth : int option, maxSetSize : int option,
                              maxCuboidBytes : int option, maxWritebackLeaves : int option,
                              maxSchemaBytes : int option, maxXmlDepth : int option})
      : CubeVal.limits =
    let val d = CubeVal.defaultLimits
    in {
      maxCells = Option.getOpt (#maxCells override, #maxCells d),
      maxAxisTuples = Option.getOpt (#maxAxisTuples override, #maxAxisTuples d),
      maxRecursionDepth = Option.getOpt (#maxRecursionDepth override, #maxRecursionDepth d),
      maxSetSize = Option.getOpt (#maxSetSize override, #maxSetSize d),
      maxCuboidBytes = Option.getOpt (#maxCuboidBytes override, #maxCuboidBytes d),
      maxWritebackLeaves = Option.getOpt (#maxWritebackLeaves override, #maxWritebackLeaves d),
      maxSchemaBytes = Option.getOpt (#maxSchemaBytes override, #maxSchemaBytes d),
      maxXmlDepth = Option.getOpt (#maxXmlDepth override, #maxXmlDepth d)
    }
    end

  (* ---- Bomb 1: Cyclic & Runaway MDX Recursion + Deep MDX Parse ---- *)

  fun testBomb1MdxCycleAndRecursion () : bool =
    let
      val nSteps = 500
      val cStep = RelCol.int "step"
      val cStepName = RelCol.string "step_name"
      val stepTbl = Rel.fromColumns [
        RelCol.tabulate cStep nSteps (fn i => i),
        RelCol.tabulate cStepName nSteps (fn i => "S" ^ Int.toString i)
      ]
      val hStep = CubeDim.buildBalanced {
        dimName = "Step", hierName = "Step", hasAll = true, allCaption = "All",
        levels = [{name = "Step", keyCol = RelCol.any cStep, nameCol = SOME (RelCol.any cStepName),
                   orderByCol = NONE, propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}],
        table = stepTbl
      }
      val stepDim = CubeDim.makeDimension {
        name = "Step", keyCol = RelCol.any cStep, hierarchies = [hStep], sourceTable = SOME stepTbl
      }
      val factRel = Rel.fromColumns [
        RelCol.tabulate cStep nSteps (fn i => i),
        RelCol.tabulate (RelCol.real "val") nSteps (fn i => Real.fromInt (i + 1))
      ]
      val schema = CubeSchema.starCube {
        name = "RecCube",
        factTable = "fact_rec",
        dims = [CubeSchema.dimUsage {roleName = "Step", dimName = "Step", factKeyCol = "step", dimKeyCol = "step"}],
        measures = [CubeSchema.measure {name = "Val", sourceCol = "val", aggKind = CubeSchema.AggSum}]
      }
      val cube = Cube.build {
        schema = schema,
        dimensions = [stepDim],
        facts = [("RecCube", Cube.FactRel factRel)]
      }

      (* 1a. Mutual cycle: A = B + 1, B = A + 1 -> #CYCLE! *)
      val csCycle =
        Cube.executeMdx cube
          "WITH MEMBER [Measures].[A] AS [Measures].[B] + 1 MEMBER [Measures].[B] AS [Measures].[A] + 1 SELECT {[Measures].[A]} ON COLUMNS FROM [RecCube] WHERE ([Step].[Step].[Step].[S0])"
      val vCycle = CellSet.valueAt (csCycle, [0])
      val cycleOk =
        (case vCycle of CubeVal.VError (CubeVal.Cycle _) => true | _ => false)
        andalso CubeVal.toString vCycle = "#CYCLE!"

      (* 1b. 500-deep Lag / PrevMember recursion under default maxRecursionDepth = 64 -> #LIMIT! *)
      val csDeep =
        Cube.executeMdx cube
          ("WITH MEMBER [Measures].[RunTot] AS "
           ^ "IIf([Step].[Step].CurrentMember.Name = \"S0\", [Measures].[Val], "
           ^ "([Step].[Step].CurrentMember.Lag(1), [Measures].[RunTot]) + [Measures].[Val]) "
           ^ "SELECT {[Measures].[RunTot]} ON COLUMNS FROM [RecCube] WHERE ([Step].[Step].[Step].[S499])")
      val vLim = CellSet.valueAt (csDeep, [0])
      val limOk =
        (case vLim of CubeVal.VError (CubeVal.LimitExceeded _) => true | _ => false)
        andalso CubeVal.toString vLim = "#LIMIT!"

      (* 1c. 500-deep nested parentheses in MDX parser > maxXmlDepth = 128 -> SyntaxError *)
      val deepMdx =
        "SELECT {" ^ repeatStr ("(", 500) ^ "[Measures].[Val]" ^ repeatStr (")", 500) ^ "} ON COLUMNS FROM [RecCube]"
      val parseOk = raisesSyntaxErr (fn () => MdxParse.parse deepMdx)
    in
      Runtime.collect ();
      cycleOk andalso limOk andalso parseOk
    end

  (* ---- Bomb 2: Cartesian CrossJoin Explosion (> 10^8 Virtual Tuples) ---- *)

  fun testBomb2CartesianCrossJoin () : bool =
    let
      fun mkDim (nm : string, card : int) =
        let
          val cId = RelCol.int (nm ^ "_id")
          val cNm = RelCol.string (nm ^ "_nm")
          val tbl = Rel.fromColumns [
            RelCol.tabulate cId card (fn i => i),
            RelCol.tabulate cNm card (fn i => nm ^ "_" ^ Int.toString i)
          ]
          val h = CubeDim.buildBalanced {
            dimName = nm, hierName = nm, hasAll = true, allCaption = "All",
            levels = [{name = nm, keyCol = RelCol.any cId, nameCol = SOME (RelCol.any cNm),
                       orderByCol = NONE, propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}],
            table = tbl
          }
        in
          (cId, CubeDim.makeDimension {name = nm, keyCol = RelCol.any cId, hierarchies = [h], sourceTable = SOME tbl})
        end

      val (cD1, d1) = mkDim ("D1", 25)
      val (cD2, d2) = mkDim ("D2", 25)
      val (cD3, d3) = mkDim ("D3", 25)
      val (cD4, d4) = mkDim ("D4", 25)
      val (cD5, d5) = mkDim ("D5", 25)
      val (cD6, d6) = mkDim ("D6", 25)

      (* 25^6 = 244,140,625 > 10^8 virtual tuples across 6 dimensions *)
      val factRel = Rel.fromColumns [
        RelCol.fromList cD1 [0],
        RelCol.fromList cD2 [0],
        RelCol.fromList cD3 [0],
        RelCol.fromList cD4 [0],
        RelCol.fromList cD5 [0],
        RelCol.fromList cD6 [0],
        RelCol.fromList (RelCol.real "v") [1.0]
      ]
      val schema = CubeSchema.starCube {
        name = "ExplodeCube",
        factTable = "fact_exp",
        dims = [
          CubeSchema.dimUsage {roleName = "D1", dimName = "D1", factKeyCol = "D1_id", dimKeyCol = "D1_id"},
          CubeSchema.dimUsage {roleName = "D2", dimName = "D2", factKeyCol = "D2_id", dimKeyCol = "D2_id"},
          CubeSchema.dimUsage {roleName = "D3", dimName = "D3", factKeyCol = "D3_id", dimKeyCol = "D3_id"},
          CubeSchema.dimUsage {roleName = "D4", dimName = "D4", factKeyCol = "D4_id", dimKeyCol = "D4_id"},
          CubeSchema.dimUsage {roleName = "D5", dimName = "D5", factKeyCol = "D5_id", dimKeyCol = "D5_id"},
          CubeSchema.dimUsage {roleName = "D6", dimName = "D6", factKeyCol = "D6_id", dimKeyCol = "D6_id"}
        ],
        measures = [CubeSchema.measure {name = "V", sourceCol = "v", aggKind = CubeSchema.AggSum}]
      }
      val cubeSsas = Cube.build {
        schema = schema,
        dimensions = [d1, d2, d3, d4, d5, d6],
        facts = [("ExplodeCube", Cube.FactRel factRel)]
      }
      val cubeMon3 = Cube.withDialect CubeSchema.DialectMondrian3 cubeSsas

      val mdx6Way =
        "SELECT {[Measures].[V]} ON COLUMNS, "
        ^ "CrossJoin([D1].[D1].[D1].Members, CrossJoin([D2].[D2].[D2].Members, "
        ^ "CrossJoin([D3].[D3].[D3].Members, CrossJoin([D4].[D4].[D4].Members, "
        ^ "CrossJoin([D5].[D5].[D5].Members, [D6].[D6].[D6].Members))))) ON ROWS "
        ^ "FROM [ExplodeCube]"

      val ssasRej = raisesCubeErr (fn () => Cube.executeMdx cubeSsas mdx6Way)
      val mon3Rej = raisesCubeErr (fn () => Cube.executeMdx cubeMon3 mdx6Way)

      (* Tight maxAxisTuples (25 * 25 = 625 > 100) and tight maxCells (25 * 25 = 625 > 200) *)
      val cubeAxisCap =
        Cube.withLimits (withLimits {
          maxCells = NONE, maxAxisTuples = SOME 100, maxRecursionDepth = NONE, maxSetSize = NONE,
          maxCuboidBytes = NONE, maxWritebackLeaves = NONE, maxSchemaBytes = NONE, maxXmlDepth = NONE
        }) cubeSsas
      val axisRej =
        raisesCubeErr (fn () =>
          Cube.executeMdx cubeAxisCap
            "SELECT {[Measures].[V]} ON COLUMNS, CrossJoin([D1].[D1].[D1].Members, [D2].[D2].[D2].Members) ON ROWS FROM [ExplodeCube]")

      val cubeCellCap =
        Cube.withLimits (withLimits {
          maxCells = SOME 200, maxAxisTuples = NONE, maxRecursionDepth = NONE, maxSetSize = NONE,
          maxCuboidBytes = NONE, maxWritebackLeaves = NONE, maxSchemaBytes = NONE, maxXmlDepth = NONE
        }) cubeSsas
      val cellRej =
        raisesCubeErr (fn () =>
          Cube.executeMdx cubeCellCap
            "SELECT [D1].[D1].[D1].Members ON COLUMNS, [D2].[D2].[D2].Members ON ROWS FROM [ExplodeCube]")
    in
      Runtime.collect ();
      ssasRej andalso mon3Rej andalso axisRej andalso cellRej
    end

  (* ---- Bomb 3: Parent-Child Cycle & Deep-Tree Bomb ---- *)

  fun testBomb3ParentChildCycleAndDeepTree () : bool =
    let
      val cId = RelCol.int "acct_id"
      val cPar = RelCol.int "parent_id"
      val cName = RelCol.string "acct_name"

      fun mkPc (tbl, maxD) =
        CubeDim.buildParentChild {
          dimName = "Acct", hierName = "Acct", hasAll = false, allCaption = "All",
          keyCol = RelCol.any cId, parentCol = RelCol.any cPar,
          nameCol = SOME (RelCol.any cName), unaryOpCol = NONE, weightCol = NONE,
          propCols = [], maxDepth = maxD, table = tbl
        }

      (* 3a. Self-loop: 1 -> 1 *)
      val tblSelf = Rel.fromColumns [
        RelCol.fromList cId [1],
        RelCol.fromOptList cPar [SOME 1],
        RelCol.fromList cName ["Self"]
      ]
      val selfRej = raisesDimErr (fn () => mkPc (tblSelf, 32))

      (* 3b. 3-node cycle: 1 -> 2 -> 3 -> 1 *)
      val tblCyc3 = Rel.fromColumns [
        RelCol.fromList cId [1, 2, 3],
        RelCol.fromOptList cPar [SOME 2, SOME 3, SOME 1],
        RelCol.fromList cName ["A", "B", "C"]
      ]
      val cyc3Rej = raisesDimErr (fn () => mkPc (tblCyc3, 32))

      (* 3c. 2,000-deep chain rejected cleanly under maxDepth = 64 in O(N) memory *)
      val nDeep = 2000
      val tblDeep = Rel.fromColumns [
        RelCol.tabulate cId nDeep (fn i => i),
        RelCol.tabulateOpt cPar nDeep (fn i => if i = 0 then NONE else SOME (i - 1)),
        RelCol.tabulate cName nDeep (fn i => "N" ^ Int.toString i)
      ]
      val deepRej = raisesDimErr (fn () => mkPc (tblDeep, 64))
    in
      Runtime.collect ();
      selfRej andalso cyc3Rej andalso deepRej
    end

  (* ---- Bomb 4: Mondrian XML & XMLA SOAP Nesting/Size/XXE Bomb ---- *)

  fun testBomb4XmlAndSoapBombs () : bool =
    let
      (* 4a. 500-deep nested Mondrian XML -> CodecError *)
      val deepMondrian =
        "<Schema name=\"B\"><Cube name=\"C\"><Table name=\"f\"/>"
        ^ repeatStr ("<Extra>", 500) ^ "<Leaf/>" ^ repeatStr ("</Extra>", 500)
        ^ "</Cube></Schema>"
      val mondrianDepthRej = raisesCodecErr (fn () => CubeSchemaCodec.fromMondrianXml deepMondrian)

      (* 4b. 500-deep nested XMLA SOAP payload -> XmlaError *)
      val deepSoap =
        "<soap:Envelope xmlns:soap=\"http://schemas.xmlsoap.org/soap/envelope/\"><soap:Body>"
        ^ "<Execute xmlns=\"urn:schemas-microsoft-com:xml-analysis\"><Command><Statement>"
        ^ repeatStr ("<Nest>", 500) ^ "SELECT" ^ repeatStr ("</Nest>", 500)
        ^ "</Statement></Command></Execute></soap:Body></soap:Envelope>"
      val soapDepthRej = raisesXmlaErr (fn () => CubeXmla.parseSoapRequest deepSoap)

      (* 4c. Oversized payload exceeding maxSchemaBytes *)
      val limSmallBytes = withLimits {
        maxCells = NONE, maxAxisTuples = NONE, maxRecursionDepth = NONE, maxSetSize = NONE,
        maxCuboidBytes = NONE, maxWritebackLeaves = NONE, maxSchemaBytes = SOME 4096, maxXmlDepth = NONE
      }
      val bigPad = repeatStr ("X", 8192)
      val bigMondrian = "<Schema name=\"Big\" description=\"" ^ bigPad ^ "\"><Cube name=\"C\"><Table name=\"f\"/></Cube></Schema>"
      val bigSoap =
        "<soap:Envelope xmlns:soap=\"http://schemas.xmlsoap.org/soap/envelope/\"><soap:Body>"
        ^ "<Execute xmlns=\"urn:schemas-microsoft-com:xml-analysis\"><Command><Statement>"
        ^ bigPad ^ "</Statement></Command></Execute></soap:Body></soap:Envelope>"
      val mondrianSizeRej = raisesCodecErr (fn () => CubeSchemaCodec.fromMondrianXmlWith limSmallBytes bigMondrian)
      val soapSizeRej = raisesXmlaErr (fn () => CubeXmla.parseSoapRequestWith limSmallBytes bigSoap)

      (* 4d. XXE external entity bomb *)
      val xxeXml =
        "<!DOCTYPE foo [<!ENTITY xxe SYSTEM \"file:///etc/passwd\">]><Schema name=\"&xxe;\"><Cube name=\"C\"><Table name=\"f\"/></Cube></Schema>"
      val xxeRej = raisesCodecErr (fn () => CubeSchemaCodec.fromMondrianXml xxeXml)
    in
      Runtime.collect ();
      mondrianDepthRej andalso soapDepthRej andalso mondrianSizeRej andalso soapSizeRej andalso xxeRej
    end

  (* ---- Bomb 5: HRU Cuboid Memory-Budget & Writeback Leaf-Count Bomb ---- *)

  fun testBomb5BudgetAndWritebackBombs () : bool =
    let
      (* 5a. CubeStore.materializeCuboid exceeding budgetBytes -> StoreError *)
      val cD1 = RelCol.int "d1"
      val cD2 = RelCol.int "d2"
      val cM = RelCol.real "m"
      val nRows = 1000
      val src = Rel.fromColumns [
        RelCol.tabulate cD1 nRows (fn i => i div 25),
        RelCol.tabulate cD2 nRows (fn i => i mod 25),
        RelCol.tabulate cM nRows (fn i => Real.fromInt i)
      ]
      val meas = [CubeSchema.measure {name = "m", sourceCol = "m", aggKind = CubeSchema.AggSum}]
      val storeRej =
        raisesStoreErr (fn () =>
          CubeStore.materializeCuboid {
            measureGroup = "MG", id = [("d1", 1), ("d2", 1)],
            dimKeyCols = [("d1", cD1), ("d2", cD2)], measures = meas,
            source = src, denseThreshold = 0.0
          } (CubeStore.empty 256))

      (* 5b. adviseHru on 6-dim lattice stays strictly within budgetBytes *)
      val hruBudget = 16384
      val hruPlan = CubeStore.adviseHru {
        dims = [("D1", [2, 10, 50]), ("D2", [2, 10, 50]), ("D3", [2, 10]),
                ("D4", [2, 8]), ("D5", [2, 8]), ("D6", [2, 6])],
        baseFactRows = 100000,
        bytesPerCell = 24,
        budgetBytes = hruBudget,
        maxCuboids = 6,
        workload = NONE
      }
      val hruOk = #estimatedBytes hruPlan <= hruBudget andalso List.length (#selected hruPlan) <= 6

      (* 5c. CubeWriteback.allocate > maxWritebackLeaves -> WritebackError *)
      val leaves200 = List.tabulate (200, fn i =>
        (("Val", [("D1", i + 1)]), CubeVal.VReal 1.0, NONE))
      val wbAllocRej =
        raisesWritebackErr (fn () =>
          CubeWriteback.allocate {
            allocMode = MdxAst.UseEqualAllocation,
            precision = CubeSchema.PrecReal,
            currentTotal = CubeVal.VReal 200.0,
            targetValue = CubeVal.VReal 400.0,
            leaves = leaves200,
            maxLeaves = 100
          } (CubeWriteback.empty "wb_bomb"))

      (* 5d. Cube.updateCubeMdx > maxWritebackLeaves -> WritebackError *)
      val tblD = Rel.fromColumns [RelCol.tabulate cD1 200 (fn i => i)]
      val hD = CubeDim.buildBalanced {
        dimName = "D1", hierName = "D1", hasAll = true, allCaption = "All",
        levels = [{name = "L1", keyCol = RelCol.any cD1, nameCol = NONE, orderByCol = NONE,
                   propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}],
        table = tblD
      }
      val dimD = CubeDim.makeDimension {name = "D1", keyCol = RelCol.any cD1, hierarchies = [hD], sourceTable = SOME tblD}
      val factD = Rel.fromColumns [
        RelCol.tabulate cD1 200 (fn i => i),
        RelCol.tabulate cM 200 (fn _ => 10.0)
      ]
      val wbSchema = CubeSchema.starCube {
        name = "WbCube", factTable = "fact_wb",
        dims = [CubeSchema.dimUsage {roleName = "D1", dimName = "D1", factKeyCol = "d1", dimKeyCol = "d1"}],
        measures = meas
      }
      val wbCube =
        Cube.withLimits (withLimits {
          maxCells = NONE, maxAxisTuples = NONE, maxRecursionDepth = NONE, maxSetSize = NONE,
          maxCuboidBytes = NONE, maxWritebackLeaves = SOME 50, maxSchemaBytes = NONE, maxXmlDepth = NONE
        }) (Cube.build {schema = wbSchema, dimensions = [dimD], facts = [("WbCube", Cube.FactRel factD)]})
      val wbMdxRej =
        raisesWritebackErr (fn () =>
          Cube.updateCubeMdx wbCube
            "UPDATE CUBE [WbCube] SET ([Measures].[m], [D1].[D1].[All]) = 5000 USE_EQUAL_ALLOCATION")
    in
      Runtime.collect ();
      storeRej andalso hruOk andalso wbAllocRej andalso wbMdxRej
    end

  (* ---- Bomb 6: 100k-Fact SQLite ROLAP/HOLAP Pushdown Bound (< 5 MiB Live Heap) ---- *)

  fun cleanupDbFiles (dbPath : string) : unit =
    List.app (fn suf =>
      OS.FileSys.remove (dbPath ^ suf) handle OS.SysErr _ => ())
      ["", "-journal", "-wal", "-shm", "-subjournal"]

  fun withTmpDb (f : string -> 'a) : 'a =
    let
      val base = OS.FileSys.tmpName ()
      val () = OS.FileSys.remove base handle OS.SysErr _ => ()
      val dbPath = base ^ "_cube_bomb.db"
      val () = cleanupDbFiles dbPath
      val res = f dbPath handle ex => (cleanupDbFiles dbPath; raise ex)
      val () = cleanupDbFiles dbPath
    in
      res
    end

  fun testBomb6Sqlite100kHolap () : bool * int =
    withTmpDb (fn dbPath =>
      let
        val opts : Sqlite.open_options = {
          vfs = NONE, readOnly = false, create = true, uri = false,
          cachePages = SOME 32, busyTimeoutMs = NONE
        }
        val db = Sqlite.openWith (dbPath, opts)
        fun run () =
          let
            val () = Sqlite.exec (db, "PRAGMA journal_mode = WAL; PRAGMA synchronous = NORMAL;")
            val () = Sqlite.exec (db,
              "CREATE TABLE facts (id INTEGER PRIMARY KEY, reg_id INTEGER, cat_id INTEGER, rev REAL);")

            val totalFacts = 100000
            val batchSize = 5000
            val insSt = Sqlite.prepare (db, "INSERT INTO facts VALUES (?1, ?2, ?3, ?4)")
            fun seedBatches startId =
              if startId >= totalFacts then ()
              else
                let
                  val endId = Int.min (totalFacts, startId + batchSize)
                  val () = Sqlite.withTransaction db SqliteSql.TxImmediate (fn _ =>
                    let
                      fun loop i =
                        if i >= endId then ()
                        else
                          (Sqlite.reset insSt;
                           Sqlite.bindInt (insSt, 1, i);
                           Sqlite.bindInt (insSt, 2, i mod 20);
                           Sqlite.bindInt (insSt, 3, (i * 3) mod 10);
                           Sqlite.bindReal (insSt, 4, Real.fromInt ((i mod 200) + 10));
                           ignore (Sqlite.step insSt);
                           loop (i + 1))
                    in
                      loop startId
                    end)
                in
                  seedBatches endId
                end
            val () = seedBatches 0
            val () = Sqlite.finalize insSt

            val maxLive = ref (sampleLiveBytes ())
            fun trackLive () =
              let val l = sampleLiveBytes ()
              in if l > !maxLive then maxLive := l else () end

            val cReg = RelCol.int "reg_id"
            val cRegGrp = RelCol.string "reg_grp"
            val cRegName = RelCol.string "reg_name"
            val regTbl = Rel.fromColumns [
              RelCol.tabulate cReg 20 (fn i => i),
              RelCol.tabulate cRegGrp 20 (fn i => "Grp_" ^ Int.toString (i div 4)),
              RelCol.tabulate cRegName 20 (fn i => "Reg_" ^ Int.toString i)
            ]
            val hReg = CubeDim.buildBalanced {
              dimName = "Region", hierName = "Region", hasAll = true, allCaption = "All",
              levels = [
                {name = "Group", keyCol = RelCol.any cRegGrp, nameCol = NONE, orderByCol = NONE,
                 propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false},
                {name = "City", keyCol = RelCol.any cReg, nameCol = SOME (RelCol.any cRegName), orderByCol = NONE,
                 propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}
              ],
              table = regTbl
            }
            val regDim = CubeDim.makeDimension {
              name = "Region", keyCol = RelCol.any cReg, hierarchies = [hReg], sourceTable = SOME regTbl
            }

            val cCat = RelCol.int "cat_id"
            val cCatName = RelCol.string "cat_name"
            val catTbl = Rel.fromColumns [
              RelCol.tabulate cCat 10 (fn i => i),
              RelCol.tabulate cCatName 10 (fn i => "Cat_" ^ Int.toString i)
            ]
            val hCat = CubeDim.buildBalanced {
              dimName = "Cat", hierName = "Cat", hasAll = true, allCaption = "All",
              levels = [{name = "Category", keyCol = RelCol.any cCat, nameCol = SOME (RelCol.any cCatName),
                         orderByCol = NONE, propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}],
              table = catTbl
            }
            val catDim = CubeDim.makeDimension {
              name = "Cat", keyCol = RelCol.any cCat, hierarchies = [hCat], sourceTable = SOME catTbl
            }

            val schema = CubeSchema.starCube {
              name = "SqlBomb",
              factTable = "facts",
              dims = [
                CubeSchema.dimUsage {roleName = "Region", dimName = "Region", factKeyCol = "reg_id", dimKeyCol = "reg_id"},
                CubeSchema.dimUsage {roleName = "Cat", dimName = "Cat", factKeyCol = "cat_id", dimKeyCol = "cat_id"}
              ],
              measures = [
                CubeSchema.measure {name = "Rev", sourceCol = "rev", aggKind = CubeSchema.AggSum},
                CubeSchema.measure {name = "Cnt", sourceCol = "", aggKind = CubeSchema.AggCount}
              ]
            }

            val cId = RelCol.int "id"
            val cRev = RelCol.real "rev"
            val cubeHolap =
              Cube.buildWithOptions {
                mode = CubeStore.ModeHolap,
                dialect = CubeSchema.DialectSsas,
                limits = withLimits {
                  maxCells = NONE, maxAxisTuples = NONE, maxRecursionDepth = NONE, maxSetSize = NONE,
                  maxCuboidBytes = SOME (1024 * 1024), maxWritebackLeaves = NONE,
                  maxSchemaBytes = NONE, maxXmlDepth = NONE
                },
                autoAdviseCuboids = false,
                maxAutoCuboids = 0,
                denseThreshold = 0.25
              } {
                schema = schema,
                dimensions = [regDim, catDim],
                facts = [("SqlBomb", Cube.FactSqlite {
                  db = db,
                  table = "facts",
                  cols = [RelCol.any cId, RelCol.any cReg, RelCol.any cCat, RelCol.any cRev]
                })]
              }
            val () = trackLive ()

            (* 6a. Selective multi-level MDX SELECT pushed to SQLite (< 100 rows pulled) *)
            val csPush =
              Cube.executeMdx cubeHolap
                ("SELECT {[Measures].[Rev], [Measures].[Cnt]} ON COLUMNS, "
                 ^ "CrossJoin({[Region].[Region].[Group].[Grp_0].Children}, {[Cat].[Cat].[Category].[Cat_0], [Cat].[Cat].[Category].[Cat_1]}) ON ROWS "
                 ^ "FROM [SqlBomb]")
            val stPush = CellSet.stats csPush
            val () = trackLive ()

            (* 6b. DRILLTHROUGH MAXROWS 20 *)
            val dt =
              Cube.drillthroughMdx cubeHolap
                "DRILLTHROUGH MAXROWS 20 SELECT {[Measures].[Rev]} ON COLUMNS FROM [SqlBomb] WHERE ([Region].[Region].[City].[Reg_0], [Cat].[Cat].[Category].[Cat_0])"
            val () = trackLive ()

            (* 6c. Materialize coarse HRU cuboid within 1 MiB budget and verify HOLAP cuboid hit *)
            val cubeMat = Cube.materializeCuboids ("SqlBomb", [[("Region", 1), ("Cat", 1)]]) cubeHolap
            val csCov =
              Cube.executeMdx cubeMat
                "SELECT {[Measures].[Rev]} ON COLUMNS, {[Region].[Region].[Group].Members} ON ROWS FROM [SqlBomb] WHERE ([Cat].[Cat].[Category].[Cat_0])"
            val stCov = CellSet.stats csCov
            val () = trackLive ()

            val pushOk =
              #rolapSqliteBatches stPush >= 1
              andalso #sqliteRowsFetched stPush > 0
              andalso #sqliteRowsFetched stPush < 100
              andalso CellSet.cellCount csPush = 16
              andalso Rel.nrows dt = 20
              andalso #molapHits stCov >= 1
              andalso #sqliteRowsFetched stCov = 0

            val fiveMiB = 5 * 1024 * 1024
            val memOk = !maxLive < fiveMiB
          in
            (pushOk andalso memOk, !maxLive)
          end
      in
        let val r = run ()
        in Sqlite.close db; r end
        handle Sqlite.SqliteError err =>
                 (print ("SQLITE_ERR: " ^ #message err ^ "\n");
                  (Sqlite.close db handle _ => ());
                  (false, 0))
             | ex => ((Sqlite.close db handle _ => ()); raise ex)
      end)

  fun fmtMiB (b : int) : string =
    Real.fmt (StringCvt.FIX (SOME 2)) (Real.fromInt b / 1048576.0)

  fun testBomb7FormulaDepthAndCycle () : bool =
    let
      val deep = repeatStr ("(", 300) ^ "1" ^ repeatStr (")", 300)
      val depthRej =
        BombHarness.expectReject {
          name = "formula-depth-bomb",
          run = fn () => Formula.parse Formula.ExcelA1 deep,
          isExpected = fn Formula.FormulaError _ => true | _ => false
        }
      val env : Formula.eval_env = {
        currentSheet = "Sheet1",
        currentCell = {row = 0, col = 0},
        dateEpoch = Formula.EpochExcel1900,
        resolveCell = fn _ => Formula.VEmpty,
        resolveName = fn (_, nm) =>
          if nm = "Foo" then
            SOME (Formula.EBinary ("+", Formula.EName {sheet = NONE, name = "Foo"}, Formula.ENum 1.0))
          else NONE,
        resolveStructRef = fn _ => NONE
      }
      val resOk =
        case Formula.eval env (Formula.EName {sheet = NONE, name = "Foo"}) of
          Formula.VErr Formula.ErrRef => true
        | _ => false
    in
      depthRej andalso resOk
    end

  fun main () : unit =
    let
      val (b6, maxLive) = testBomb6Sqlite100kHolap ()
    in
      BombHarness.runSuite {
        suite = "cube-bomb-bound",
        checks = [
          ("mdx-cycle-rec", testBomb1MdxCycleAndRecursion),
          ("crossjoin-bomb", testBomb2CartesianCrossJoin),
          ("pc-cycle-deep", testBomb3ParentChildCycleAndDeepTree),
          ("xml-soap-bomb", testBomb4XmlAndSoapBombs),
          ("budget-writeback", testBomb5BudgetAndWritebackBombs),
          ("sqlite-100k", fn () => b6),
          ("formula-depth-cycle", testBomb7FormulaDepthAndCycle)
        ]
      };
      print ("INFO cube-bomb-bound: maxLive=" ^ fmtMiB maxLive ^ " MiB\n")
    end
end

val () = CubeBombBound.main ()
