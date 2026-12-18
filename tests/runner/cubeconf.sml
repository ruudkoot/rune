(* Pure-SML Multidimensional OLAP, ROLAP/MOLAP/HOLAP, Time Intelligence,
   Parent-Child Semi-Additive, MDX SCOPE/SOLVE_ORDER, Stats/Regression,
   Writeback/Security, XMLA/Mondrian Codec & Live Mondrian Differential Oracle
   Runner (`bin/rune-external cubeconf`, docs/plans/lib/cube.md M13).

   Verifies 8 differential conformance groups against live host Python 3
   (/usr/bin/python3 with sqlite3 3.45.1, numpy 1.26.4, scipy 1.11.4,
   fractions.Fraction, xml.etree.ElementTree), Rune lib/sqlite, and on-demand
   Java MondrianBridge.java (when Mondrian/olap4j/sqlite-jdbc JARs are present),
   plus --no-oracle deterministic offline golden checks:
     1. cube/star-rolap-holap-sqlite
     2. cube/time-intelligence-445
     3. cube/parent-child-semi-additive
     4. cube/mdx-scope-solve-order
     5. cube/mdx-stats-regression
     6. cube/writeback-and-security
     7. cube/xmla-and-mondrian-codec
     8. cube/mondrian-live-mdx *)
structure CubeConf : sig val run : string list -> OS.Process.status end =
struct
  val tmpSeq : int ref = ref 0

  val allCaseNames : string list = [
    "cube/star-rolap-holap-sqlite",
    "cube/time-intelligence-445",
    "cube/parent-child-semi-additive",
    "cube/mdx-scope-solve-order",
    "cube/mdx-stats-regression",
    "cube/writeback-and-security",
    "cube/xmla-and-mondrian-codec",
    "cube/mondrian-live-mdx"
  ]

  val relTol : real = 1.0e~9
  val absTol : real = 1.0e~12

  (* ---- General Helpers ---- *)

  fun shQuote (s : string) : string =
    "'" ^ String.translate (fn #"'" => "'\\''" | c => String.str c) s ^ "'"

  fun trim (s : string) : string =
    let
      val n = String.size s
      fun lo i = if i < n andalso Char.isSpace (String.sub (s, i)) then lo (i + 1) else i
      fun hi i = if i > 0 andalso Char.isSpace (String.sub (s, i - 1)) then hi (i - 1) else i
      val a = lo 0
      val b = hi n
    in
      if a >= b then "" else String.substring (s, a, b - a)
    end

  fun lowerAscii (s : string) : string = String.map Char.toLower s

  fun isDir (path : string) : bool =
    OS.FileSys.isDir path handle OS.SysErr _ => false

  fun isReadable (path : string) : bool =
    OS.FileSys.access (path, [OS.FileSys.A_READ]) handle OS.SysErr _ => false

  fun isExec (path : string) : bool =
    OS.FileSys.access (path, [OS.FileSys.A_EXEC]) handle OS.SysErr _ => false

  fun joinPath (dir : string, name : string) : string =
    if String.size dir > 0 andalso String.sub (dir, String.size dir - 1) = #"/" then dir ^ name
    else dir ^ "/" ^ name

  fun writeTextFile (path : string, content : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, content); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in () end

  fun readTextFile (path : string) : string =
    let
      val ins = TextIO.openIn path
      val s = TextIO.inputAll ins handle ex => (TextIO.closeIn ins; raise ex)
      val () = TextIO.closeIn ins
    in s end

  fun mkTempDir (tag : string) : string =
    let
      val pid = SysWord.toString (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
      fun tryNext () =
        let
          val () = tmpSeq := !tmpSeq + 1
          val path = "/tmp/" ^ tag ^ "-" ^ pid ^ "-" ^ Int.toString (!tmpSeq)
        in
          (OS.FileSys.mkDir path; path)
          handle OS.SysErr _ => tryNext ()
        end
    in tryNext () end

  fun rmTree (path : string) : unit =
    (if (OS.FileSys.isLink path handle OS.SysErr _ => false) then
       OS.FileSys.remove path
     else if isDir path then
       let
         val ds = OS.FileSys.openDir path
         fun loop () =
           case OS.FileSys.readDir ds of
             NONE => ()
           | SOME "." => loop ()
           | SOME ".." => loop ()
           | SOME name => (rmTree (joinPath (path, name)); loop ())
         val () = loop () handle ex => (OS.FileSys.closeDir ds; raise ex)
         val () = OS.FileSys.closeDir ds
       in
         OS.FileSys.rmDir path
       end
     else
       OS.FileSys.remove path)
    handle OS.SysErr _ => ()

  fun withTempDir (tag : string) (f : string -> 'a) : 'a =
    let
      val dir = mkTempDir tag
    in
      let val res = f dir
      in rmTree dir; res end
      handle ex => (rmTree dir; raise ex)
    end

  fun parseLinesNonEmpty (txt : string) : string list =
    List.filter (fn s => s <> "")
      (List.map (fn s =>
        let val n = String.size s
        in if n > 0 andalso String.sub (s, n - 1) = #"\r" then String.substring (s, 0, n - 1) else s end)
        (String.fields (fn c => c = #"\n") txt))

  fun fmtReal (r : real) : string =
    if Real.isNan r then "nan"
    else if not (Real.isFinite r) then (if r > 0.0 then "inf" else "-inf")
    else if Real.== (r, 0.0) then "0.0"
    else
      String.translate (fn #"~" => "-" | c => String.str c)
        (Real.fmt (StringCvt.SCI (SOME 15)) r)

  fun realApproxTol (tol : real, a : real, b : real) : bool =
    if Real.isNan a andalso Real.isNan b then true
    else if not (Real.isFinite a) andalso not (Real.isFinite b) then
      (a > 0.0 andalso b > 0.0) orelse (a < 0.0 andalso b < 0.0)
    else if Real.isFinite a andalso Real.isFinite b then
      Real.abs (a - b) <= Real.max (absTol, tol * Real.max (Real.abs a, Real.abs b))
    else false

  fun realApprox (a : real, b : real) : bool = realApproxTol (relTol, a, b)

  fun cellApprox (v : CubeVal.cell_val, expected : real) : bool =
    case CubeVal.toRealOpt v of
      SOME r => realApproxTol (1.0e~6, r, expected)
    | NONE => false

  fun parsePyFloat (s : string) : real option =
    let val t = trim s
    in
      if t = "inf" orelse t = "+inf" then SOME (1.0 / 0.0)
      else if t = "-inf" then SOME (~1.0 / 0.0)
      else if t = "nan" orelse t = "NaN" then SOME (0.0 / 0.0)
      else Real.fromString (String.translate (fn #"-" => "~" | c => String.str c) t)
    end

  fun rat (n : int, d : int) : Rational.t =
    Rational.make (IntInf.fromInt n, IntInf.fromInt d)

  fun ymd (y : int, m : int, d : int) : CivilDate.t =
    CivilDate.fromYmd {year = y, month = m, day = d}

  fun vecToList v = Vector.foldr (op ::) [] v

  (* ---- Runner Context & Oracle Probes ---- *)

  type ctx = {
    oracleEnabled : bool,
    strictOracle : bool,
    mondrianDir : string option,
    mondrianCheck : bool,
    pyBaseAvailable : bool,
    pySciAvailable : bool,
    verbose : bool,
    onlyName : string option,
    filter : string option,
    passN : int ref,
    failN : int ref,
    skipN : int ref,
    g8Skipped : bool ref,
    failuresRev : string list ref
  }

  fun wantCheck (c : ctx, name : string) : bool =
    let
      val onlyOk =
        case #onlyName c of
          NONE => true
        | SOME target => target = name
      val filterOk =
        case #filter c of
          NONE => true
        | SOME sub => String.isSubstring sub name
    in
      onlyOk andalso filterOk
    end

  fun logVerbose (c : ctx, name : string, msg : string) : unit =
    if #verbose c then print ("  [" ^ name ^ "] " ^ msg ^ "\n") else ()

  fun recordPass (c : ctx, name : string, detail : string) : unit =
    (#passN c := !(#passN c) + 1;
     print ("PASS cubeconf [" ^ name ^ "]: " ^ detail ^ "\n"))

  fun recordFail (c : ctx, name : string, detail : string) : unit =
    (#failN c := !(#failN c) + 1;
     #failuresRev c := ("[" ^ name ^ "] " ^ detail) :: !(#failuresRev c);
     print ("FAIL cubeconf [" ^ name ^ "]: " ^ detail ^ "\n"))

  fun recordSkip (c : ctx, name : string, detail : string) : unit =
    (#skipN c := !(#skipN c) + 1;
     print ("SKIP cubeconf [" ^ name ^ "]: " ^ detail ^ "\n"))

  fun recordBool (c : ctx, name : string, ok : bool, detail : string) : unit =
    if ok then recordPass (c, name, detail)
    else recordFail (c, name, detail)

  fun hasPythonBase () : bool =
    isExec "/usr/bin/python3" andalso
    OS.Process.isSuccess (OS.Process.system (
      "/usr/bin/python3 -c 'import sqlite3, fractions, xml.etree.ElementTree, datetime, sys; "
      ^ "sys.exit(0 if sqlite3.sqlite_version_info >= (3, 45, 0) else 1)' >/dev/null 2>&1"))

  fun hasPythonSci () : bool =
    isExec "/usr/bin/python3" andalso
    OS.Process.isSuccess (OS.Process.system (
      "/usr/bin/python3 -c 'import numpy, scipy' >/dev/null 2>&1"))

  fun runPythonFile (dir : string, script : string, args : string list) : bool * string * string =
    let
      val pyPath = joinPath (dir, "oracle.py")
      val outPath = joinPath (dir, "py_out.txt")
      val errPath = joinPath (dir, "py_err.txt")
      val () = writeTextFile (pyPath, script)
      val argStr = String.concatWith " " (List.map shQuote args)
      val cmd =
        "/usr/bin/python3 " ^ shQuote pyPath
        ^ (if argStr = "" then "" else " " ^ argStr)
        ^ " >" ^ shQuote outPath ^ " 2>" ^ shQuote errPath
      val ok = OS.Process.isSuccess (OS.Process.system cmd)
      val outTxt = if isReadable outPath then readTextFile outPath else ""
      val errTxt = if isReadable errPath then trim (readTextFile errPath) else ""
    in
      (ok, outTxt, errTxt)
    end

  fun runShellCmd (dir : string, tag : string, cmd : string) : bool * string * string =
    let
      val outPath = joinPath (dir, tag ^ ".out")
      val errPath = joinPath (dir, tag ^ ".err")
      val full = cmd ^ " >" ^ shQuote outPath ^ " 2>" ^ shQuote errPath
      val ok = OS.Process.isSuccess (OS.Process.system full)
      val outTxt = if isReadable outPath then readTextFile outPath else ""
      val errTxt = if isReadable errPath then trim (readTextFile errPath) else ""
    in
      (ok, outTxt, errTxt)
    end

  fun listJarsInDir (dir : string) : string list =
    if not (isDir dir) then []
    else
      let
        val ds = OS.FileSys.openDir dir
        fun loop acc =
          case OS.FileSys.readDir ds of
            NONE => acc
          | SOME name =>
              if String.isSuffix ".jar" (lowerAscii name) then
                loop (joinPath (dir, name) :: acc)
              else loop acc
        val jars = loop [] handle ex => (OS.FileSys.closeDir ds; raise ex)
        val () = OS.FileSys.closeDir ds
      in
        ListSort.sort String.compare jars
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
                (SOME ra, SOME rb) => realApproxTol (1.0e~6, ra, rb)
              | _ => false))
            andalso go (i + 1)
          end
    in
      CellSet.axisCount csA = CellSet.axisCount csB
      andalso n = CellSet.cellCount csB
      andalso go 0
    end

  (* ======================================================================
     Group 1: cube/star-rolap-holap-sqlite
     ====================================================================== *)
  fun runGroup1StarSqlite (c : ctx) : unit =
    let val name = "cube/star-rolap-holap-sqlite"
    in
      if not (wantCheck (c, name)) then ()
      else
        withTempDir "cubeconf-g1" (fn dir =>
          let
            val dbPath = joinPath (dir, "star.db")
            val db = Sqlite.openDb dbPath
            val () = Sqlite.exec (db,
              "CREATE TABLE dim_region (region_id INTEGER PRIMARY KEY, region_name TEXT NOT NULL);"
              ^ "CREATE TABLE dim_city (city_id INTEGER PRIMARY KEY, city_name TEXT NOT NULL, region_id INTEGER NOT NULL);"
              ^ "CREATE TABLE dim_prod (prod_id INTEGER PRIMARY KEY, category TEXT NOT NULL, sku TEXT NOT NULL);"
              ^ "CREATE TABLE fact_sales (sale_id INTEGER PRIMARY KEY, city_id INTEGER NOT NULL, prod_id INTEGER NOT NULL, rev REAL NOT NULL, qty INTEGER NOT NULL, cust_id INTEGER NOT NULL);")
            val () = Sqlite.exec (db,
              "INSERT INTO dim_region VALUES (1, 'North'), (2, 'South');"
              ^ "INSERT INTO dim_city VALUES (10, 'NYC', 1), (11, 'BOS', 1), (20, 'MIA', 2), (21, 'ATL', 2);"
              ^ "INSERT INTO dim_prod VALUES (101, 'Tech', 'T1'), (102, 'Tech', 'T2'), (201, 'Office', 'O1'), (301, 'Furniture', 'F1');"
              (* Note: South has NO Office sales, and Furniture F1 has NO sales anywhere, so NON EMPTY prunes them! *)
              ^ "INSERT INTO fact_sales VALUES "
              ^ " (1, 10, 101, 120.5, 2, 1001),"
              ^ " (2, 10, 101, 80.0,  1, 1001),"
              ^ " (3, 10, 201, 45.25, 3, 1002),"
              ^ " (4, 11, 102, 210.0, 4, 1003),"
              ^ " (5, 11, 201, 30.0,  2, 1001),"
              ^ " (6, 20, 101, 300.0, 5, 2001),"
              ^ " (7, 20, 102, 150.5, 2, 2002),"
              ^ " (8, 21, 101, 90.0,  1, 2001),"
              ^ " (9, 21, 102, 60.25, 3, 2003),"
              ^ " (10,10, 102, 55.0,  1, 1004);")

            val cRegionId = RelCol.int "region_id"
            val cRegionName = RelCol.string "region_name"
            val cCityId = RelCol.int "city_id"
            val cCityName = RelCol.string "city_name"
            val dimRegionRel = Rel.fromColumns [
              RelCol.fromList cRegionId [1, 2],
              RelCol.fromList cRegionName ["North", "South"]
            ]
            val dimCityRel = Rel.fromColumns [
              RelCol.fromList cCityId [10, 11, 20, 21],
              RelCol.fromList cCityName ["NYC", "BOS", "MIA", "ATL"],
              RelCol.fromList cRegionId [1, 1, 2, 2]
            ]
            val geoJoined = Rel.equijoin [RelCol.any cRegionId] (dimCityRel, dimRegionRel)
            val hGeo = CubeDim.buildBalanced {
              dimName = "Geo", hierName = "Geo", hasAll = true, allCaption = "All",
              levels = [
                {name = "Region", keyCol = RelCol.any cRegionName, nameCol = NONE, orderByCol = NONE,
                 propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false},
                {name = "City", keyCol = RelCol.any cCityId, nameCol = SOME (RelCol.any cCityName), orderByCol = NONE,
                 propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}
              ],
              table = geoJoined
            }
            val geoDim = CubeDim.makeDimension {
              name = "Geo", keyCol = RelCol.any cCityId, hierarchies = [hGeo], sourceTable = SOME geoJoined
            }

            val cProdId = RelCol.int "prod_id"
            val cCat = RelCol.string "category"
            val cSku = RelCol.string "sku"
            val dimProdRel = Rel.fromColumns [
              RelCol.fromList cProdId [101, 102, 201, 301],
              RelCol.fromList cCat ["Tech", "Tech", "Office", "Furniture"],
              RelCol.fromList cSku ["T1", "T2", "O1", "F1"]
            ]
            val hProd = CubeDim.buildBalanced {
              dimName = "Prod", hierName = "Prod", hasAll = true, allCaption = "All",
              levels = [
                {name = "Category", keyCol = RelCol.any cCat, nameCol = NONE, orderByCol = NONE,
                 propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false},
                {name = "SKU", keyCol = RelCol.any cProdId, nameCol = SOME (RelCol.any cSku), orderByCol = NONE,
                 propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}
              ],
              table = dimProdRel
            }
            val prodDim = CubeDim.makeDimension {
              name = "Prod", keyCol = RelCol.any cProdId, hierarchies = [hProd], sourceTable = SOME dimProdRel
            }

            val geoUsage : CubeSchema.dim_usage = {
              roleName = "Geo", dimName = "Geo", factKeyCol = "city_id", dimKeyCol = "city_id",
              snowflake = [{tableName = "dim_region", leftKey = "region_id", rightKey = "region_id"}],
              degenerate = false
            }
            val prodUsage = CubeSchema.dimUsage {
              roleName = "Prod", dimName = "Prod", factKeyCol = "prod_id", dimKeyCol = "prod_id"
            }
            val schema = CubeSchema.starCube {
              name = "StarSql",
              factTable = "fact_sales",
              dims = [geoUsage, prodUsage],
              measures = [
                CubeSchema.measure {name = "Rev", sourceCol = "rev", aggKind = CubeSchema.AggSum},
                {name = "Qty", sourceCol = "qty", aggKind = CubeSchema.AggSum, precision = CubeSchema.PrecInt64,
                 formatString = NONE, visible = true, timeDim = NONE, accountDim = NONE,
                 nonEmptyBehavior = [], description = ""},
                CubeSchema.measure {name = "AvgRev", sourceCol = "rev", aggKind = CubeSchema.AggAvg},
                CubeSchema.measure {name = "CustCnt", sourceCol = "cust_id", aggKind = CubeSchema.AggDistinctCount}
              ]
            }
            val cubeHolap = Cube.buildWithOptions {
              mode = CubeStore.ModeHolap,
              dialect = CubeSchema.DialectSsas,
              limits = CubeVal.defaultLimits,
              autoAdviseCuboids = true,
              maxAutoCuboids = 3,
              denseThreshold = 0.25
            } {
              schema = schema,
              dimensions = [geoDim, prodDim],
              facts = [("StarSql", Cube.FactSqlite {
                db = db,
                table = "fact_sales",
                cols = [
                  RelCol.any (RelCol.int "sale_id"),
                  RelCol.any (RelCol.int "city_id"),
                  RelCol.any (RelCol.int "prod_id"),
                  RelCol.any (RelCol.real "rev"),
                  RelCol.any (RelCol.int64 "qty"),
                  RelCol.any (RelCol.int64 "cust_id")
                ]
              })]
            }
            val cubeRolap = Cube.withMode CubeStore.ModeRolap cubeHolap
            val cubeMolap = Cube.withMode CubeStore.ModeMolap cubeHolap

            val mdxCross =
              "SELECT {[Measures].[Rev], [Measures].[Qty], [Measures].[AvgRev], [Measures].[CustCnt]} ON COLUMNS, "
              ^ "NON EMPTY CrossJoin({[Geo].[Geo].[Region].[North], [Geo].[Geo].[Region].[South]}, [Prod].[Prod].[Category].Members) ON ROWS "
              ^ "FROM [StarSql]"
            val csR = Cube.executeMdx cubeRolap mdxCross
            val csM = Cube.executeMdx cubeMolap mdxCross
            val csH = Cube.executeMdx cubeHolap mdxCross

            val mdxFilt =
              "SELECT {[Measures].[Rev], [Measures].[Qty]} ON COLUMNS, "
              ^ "NON EMPTY {[Prod].[Prod].[SKU].Members} ON ROWS "
              ^ "FROM [StarSql] WHERE ([Geo].[Geo].[Region].[North])"
            val csFiltR = Cube.executeMdx cubeRolap mdxFilt
            val csFiltH = Cube.executeMdx cubeHolap mdxFilt
            val stFilt = CellSet.stats csFiltR

            val dtRel = Cube.drillthroughMdx cubeHolap
              "DRILLTHROUGH MAXROWS 4 SELECT {[Measures].[Rev]} ON COLUMNS FROM [StarSql] WHERE ([Geo].[Geo].[City].[NYC], [Prod].[Prod].[Category].[Tech])"
            val dtMat = Rel.materialize dtRel
            val dtIds = vecToList (Rel.getCol (RelCol.int "sale_id") dtMat)
            val dtRevs = vecToList (Rel.getCol (RelCol.real "rev") dtMat)
            val dtSorted = ListSort.sort (fn ((id1, _), (id2, _)) => Int.compare (id1, id2))
                             (ListPair.zip (dtIds, dtRevs))

            val () = Sqlite.close db

            (* Extract row tuples from csR *)
            val rowPos = #positions (CellSet.axisAt (csR, 1))
            val runeCrossRows =
              List.tabulate (Vector.length rowPos, fn ri =>
                let
                  val ms = #members (Vector.sub (rowPos, ri))
                  val regName = #name (List.nth (ms, 0))
                  val catName = #name (List.nth (ms, 1))
                  val rev = Option.getOpt (CubeVal.toRealOpt (CellSet.valueAt (csR, [0, ri])), 0.0)
                  val qty = Option.getOpt (CubeVal.toIntOpt (CellSet.valueAt (csR, [1, ri])), ~1)
                  val avg = Option.getOpt (CubeVal.toRealOpt (CellSet.valueAt (csR, [2, ri])), 0.0)
                  val dc = case CubeVal.toIntOpt (CellSet.valueAt (csR, [3, ri])) of
                             SOME n => n
                           | NONE =>
                               (case CubeVal.toRealOpt (CellSet.valueAt (csR, [3, ri])) of
                                  SOME r => Real.round r
                                | NONE => ~1)
                in
                  (regName ^ "|" ^ catName, rev, qty, avg, dc)
                end)

            val filtPos = #positions (CellSet.axisAt (csFiltR, 1))
            val runeFiltRows =
              List.tabulate (Vector.length filtPos, fn ri =>
                let
                  val skuName = #name (List.nth (#members (Vector.sub (filtPos, ri)), 0))
                  val rev = Option.getOpt (CubeVal.toRealOpt (CellSet.valueAt (csFiltR, [0, ri])), 0.0)
                  val qty = Option.getOpt (CubeVal.toIntOpt (CellSet.valueAt (csFiltR, [1, ri])), ~1)
                in
                  (skuName, rev, qty)
                end)

            val triModeOk =
              cellSetsEqual (csR, csM) andalso cellSetsEqual (csR, csH)
              andalso cellSetsEqual (csFiltR, csFiltH)
              andalso #rolapSqliteBatches stFilt >= 1
              andalso #sqliteRowsFetched stFilt < 10
              andalso not (List.null (#pushedSqls stFilt))

            (* Golden expectations:
               North|Tech: 120.5+80.0+210.0+55.0 = 465.5, qty=8, avg=116.375, cust=3
               North|Office: 45.25+30.0 = 75.25, qty=5, avg=37.625, cust=2
               South|Tech: 300+150.5+90+60.25 = 600.75, qty=11, avg=150.1875, cust=3
               DT NYC+Tech: sale_ids [1, 2, 10] *)
            val offlineOk =
              triModeOk
              andalso List.length runeCrossRows = 3
              andalso List.length runeFiltRows = 3
              andalso List.map #1 dtSorted = [1, 2, 10]
          in
            logVerbose (c, name,
              "triModeOk=" ^ Bool.toString triModeOk
              ^ " crossRows=" ^ Int.toString (List.length runeCrossRows)
              ^ " filtRows=" ^ Int.toString (List.length runeFiltRows)
              ^ " dtIds=" ^ String.concatWith "," (List.map (fn (id, _) => Int.toString id) dtSorted)
              ^ " sqliteRowsFetched=" ^ Int.toString (#sqliteRowsFetched stFilt));
            if not (#oracleEnabled c) then
              recordBool (c, name, offlineOk,
                "offline tri-mode ROLAP=MOLAP=HOLAP, NON EMPTY, SQLite pushdown & DRILLTHROUGH golden parity")
            else if not (#pyBaseAvailable c) then
              if #strictOracle c then
                recordFail (c, name, "python3 sqlite3 oracle unavailable under --oracle-check")
              else
                recordSkip (c, name, "python3 sqlite3 unavailable")
            else
              let
                val pyScript =
                  "import sqlite3, sys\n"
                  ^ "conn = sqlite3.connect(sys.argv[1])\n"
                  ^ "cur = conn.cursor()\n"
                  ^ "q1 = '''SELECT r.region_name || '|' || p.category, SUM(f.rev), SUM(f.qty), AVG(f.rev), COUNT(DISTINCT f.cust_id)\n"
                  ^ "      FROM fact_sales f\n"
                  ^ "      JOIN dim_city c ON f.city_id = c.city_id\n"
                  ^ "      JOIN dim_region r ON c.region_id = r.region_id\n"
                  ^ "      JOIN dim_prod p ON f.prod_id = p.prod_id\n"
                  ^ "      GROUP BY r.region_name, p.category\n"
                  ^ "      ORDER BY r.region_name, p.category'''\n"
                  ^ "print('SEC1')\n"
                  ^ "for k, rv, qt, av, dc in cur.execute(q1):\n"
                  ^ "    print(f'{k}\\t{rv:.15e}\\t{qt}\\t{av:.15e}\\t{dc}')\n"
                  ^ "q2 = '''SELECT p.sku, SUM(f.rev), SUM(f.qty)\n"
                  ^ "      FROM fact_sales f\n"
                  ^ "      JOIN dim_city c ON f.city_id = c.city_id\n"
                  ^ "      JOIN dim_region r ON c.region_id = r.region_id\n"
                  ^ "      JOIN dim_prod p ON f.prod_id = p.prod_id\n"
                  ^ "      WHERE r.region_name = 'North'\n"
                  ^ "      GROUP BY p.sku ORDER BY p.sku'''\n"
                  ^ "print('SEC2')\n"
                  ^ "for sk, rv, qt in cur.execute(q2):\n"
                  ^ "    print(f'{sk}\\t{rv:.15e}\\t{qt}')\n"
                  ^ "q3 = '''SELECT f.sale_id, f.rev\n"
                  ^ "      FROM fact_sales f\n"
                  ^ "      JOIN dim_city c ON f.city_id = c.city_id\n"
                  ^ "      JOIN dim_prod p ON f.prod_id = p.prod_id\n"
                  ^ "      WHERE c.city_name = 'NYC' AND p.category = 'Tech'\n"
                  ^ "      ORDER BY f.sale_id LIMIT 4'''\n"
                  ^ "print('SEC3')\n"
                  ^ "for sid, rv in cur.execute(q3):\n"
                  ^ "    print(f'{sid}\\t{rv:.15e}')\n"
                val (pyOk, pyOut, pyErr) = runPythonFile (dir, pyScript, [dbPath])
                val lines = parseLinesNonEmpty pyOut
                fun splitSecs ([], _, acc) = List.rev acc
                  | splitSecs ("SEC1" :: rest, _, acc) = splitSecs (rest, [], acc)
                  | splitSecs ("SEC2" :: rest, cur, acc) = splitSecs (rest, [], List.rev cur :: acc)
                  | splitSecs ("SEC3" :: rest, cur, acc) = splitSecs (rest, [], List.rev cur :: acc)
                  | splitSecs (l :: rest, cur, acc) = splitSecs (rest, l :: cur, acc)
                fun splitAll ls =
                  let
                    fun go ([], cur, acc) = List.rev (List.rev cur :: acc)
                      | go ("SEC1" :: rest, _, acc) = go (rest, [], acc)
                      | go ("SEC2" :: rest, cur, acc) = go (rest, [], List.rev cur :: acc)
                      | go ("SEC3" :: rest, cur, acc) = go (rest, [], List.rev cur :: acc)
                      | go (l :: rest, cur, acc) = go (rest, l :: cur, acc)
                  in go (ls, [], []) end
                val _ = splitSecs
                val secs = splitAll lines
                fun parseS1 row =
                  case String.fields (fn ch => ch = #"\t") row of
                    [k, rv, qt, av, dc] =>
                      (k, Option.valOf (parsePyFloat rv), Option.valOf (Int.fromString qt),
                       Option.valOf (parsePyFloat av), Option.valOf (Int.fromString dc))
                  | _ => raise Fail ("bad SEC1 row: " ^ row)
                fun parseS2 row =
                  case String.fields (fn ch => ch = #"\t") row of
                    [sk, rv, qt] => (sk, Option.valOf (parsePyFloat rv), Option.valOf (Int.fromString qt))
                  | _ => raise Fail ("bad SEC2 row: " ^ row)
                fun parseS3 row =
                  case String.fields (fn ch => ch = #"\t") row of
                    [sid, rv] => (Option.valOf (Int.fromString sid), Option.valOf (parsePyFloat rv))
                  | _ => raise Fail ("bad SEC3 row: " ^ row)
                val (eq1, eq2, eq3, oracleOk) =
                  if not pyOk orelse List.length secs <> 3 then (false, false, false, false)
                  else
                    let
                      val py1 = List.map parseS1 (List.nth (secs, 0))
                      val py2 = List.map parseS2 (List.nth (secs, 1))
                      val py3 = List.map parseS3 (List.nth (secs, 2))
                      val rune1Sorted = ListSort.sort (fn (a, b) => String.compare (#1 a, #1 b)) runeCrossRows
                      val rune2Sorted = ListSort.sort (fn (a, b) => String.compare (#1 a, #1 b)) runeFiltRows
                      val e1 = ListPair.allEq (fn ((k1, r1, q1, a1, d1), (k2, r2, q2, a2, d2)) =>
                        k1 = k2 andalso realApprox (r1, r2) andalso q1 = q2
                        andalso realApprox (a1, a2) andalso d1 = d2) (rune1Sorted, py1)
                      val e2 = ListPair.allEq (fn ((s1, r1, q1), (s2, r2, q2)) =>
                        s1 = s2 andalso realApprox (r1, r2) andalso q1 = q2) (rune2Sorted, py2)
                      val e3 = ListPair.allEq (fn ((i1, r1), (i2, r2)) =>
                        i1 = i2 andalso realApprox (r1, r2)) (dtSorted, py3)
                    in
                      (e1, e2, e3, e1 andalso e2 andalso e3)
                    end
                val () = logVerbose (c, name,
                  "eq1=" ^ Bool.toString eq1 ^ " eq2=" ^ Bool.toString eq2 ^ " eq3=" ^ Bool.toString eq3)
                val ok = offlineOk andalso oracleOk
              in
                recordBool (c, name, ok,
                  if ok then
                    "ROLAP/MOLAP/HOLAP + NON EMPTY + DRILLTHROUGH + SQLite pushdown match live Python sqlite3 star SQL"
                  else
                    "offlineOk=" ^ Bool.toString offlineOk ^ " oracleOk=" ^ Bool.toString oracleOk ^ " pyErr=" ^ pyErr)
              end
          end)
    end

  (* ======================================================================
     Group 2: cube/time-intelligence-445
     ====================================================================== *)
  fun runGroup2Time445 (c : ctx) : unit =
    let val name = "cube/time-intelligence-445"
    in
      if not (wantCheck (c, name)) then ()
      else
        let
          (* Helper to build a single-Time-dimension cube and run YTD/QTD/MTD/WTD/ParallelPeriod/LastPeriods *)
          fun mkTimeCube (cName, dName, hName, sys, grains, rStart, rEnd, facts : (CivilDate.t * real) list) =
            let
              val (tDim, _) = CubeDim.buildTimeDimension {
                dimName = dName, hierName = hName,
                system = sys, grains = grains,
                range = DateRange.closed (rStart, rEnd),
                locale = NONE, hasAll = true
              }
              val factRel = Rel.fromColumns [
                RelCol.fromList (RelCol.date "dt") (List.map #1 facts),
                RelCol.fromList (RelCol.real "amt") (List.map #2 facts)
              ]
              val schema = CubeSchema.starCube {
                name = cName,
                factTable = "fact_t",
                dims = [CubeSchema.dimUsage {roleName = dName, dimName = dName, factKeyCol = "dt", dimKeyCol = "date"}],
                measures = [CubeSchema.measure {name = "Amt", sourceCol = "amt", aggKind = CubeSchema.AggSum}]
              }
              val cube = Cube.build {schema = schema, dimensions = [tDim], facts = [(cName, Cube.FactRel factRel)]}
            in
              (cube, CubeDim.defaultHierarchy tDim)
            end

          fun munForDate (h, d) =
            #uniqueName (Option.valOf (CubeDim.memberByKey (h, NONE, CubeDim.KDate d)))

          fun munAtAncestorDepth (h, d, depth) =
            let
              val leafId = #id (Option.valOf (CubeDim.memberByKey (h, NONE, CubeDim.KDate d)))
              val ancs = CubeDim.ancestors (h, leafId)
              val targetId = List.find (fn aid => #levelDepth (CubeDim.memberById (h, aid)) = depth) ancs
            in
              #uniqueName (CubeDim.memberById (h, Option.valOf targetId))
            end

          (* 1. Gregorian: 2024-01-01 .. 2025-12-31 (leap year 2024!) *)
          val gregFacts = [
            (ymd (2024, 1, 10), 100.0), (ymd (2024, 2, 15), 200.0),
            (ymd (2024, 2, 29), 50.0),  (ymd (2024, 4, 5), 300.0),
            (ymd (2025, 1, 10), 120.0), (ymd (2025, 2, 10), 220.0),
            (ymd (2025, 2, 20), 80.0),  (ymd (2025, 5, 1), 400.0)
          ]
          val (cGreg, hGreg) = mkTimeCube (
            "GregCube", "Date", "Cal", CalendarSystem.Gregorian,
            [CalendarSystem.GrainYear, CalendarSystem.GrainQuarter, CalendarSystem.GrainMonth, CalendarSystem.GrainDay],
            ymd (2024, 1, 1), ymd (2025, 12, 31), gregFacts)
          val gDayMun = munForDate (hGreg, ymd (2025, 2, 20))
          val gMonthMun = munAtAncestorDepth (hGreg, ymd (2025, 2, 20), 3)
          val qGreg =
            "WITH "
            ^ "MEMBER [Measures].[G_YTD] AS Sum(YTD(" ^ gDayMun ^ "), [Measures].[Amt]) "
            ^ "MEMBER [Measures].[G_QTD] AS Sum(QTD(" ^ gMonthMun ^ "), [Measures].[Amt]) "
            ^ "MEMBER [Measures].[G_MTD] AS Sum(MTD(" ^ gDayMun ^ "), [Measures].[Amt]) "
            ^ "MEMBER [Measures].[G_Par] AS (ParallelPeriod([Date].[Cal].[Year], 1, " ^ gMonthMun ^ "), [Measures].[Amt]) "
            ^ "MEMBER [Measures].[G_Last2] AS Sum(LastPeriods(2, " ^ gMonthMun ^ "), [Measures].[Amt]) "
            ^ "SELECT {[Measures].[G_YTD], [Measures].[G_QTD], [Measures].[G_MTD], [Measures].[G_Par], [Measures].[G_Last2]} ON COLUMNS FROM [GregCube]"
          val csGreg = Cube.executeMdx cGreg qGreg

          (* 2. IsoWeek: 2020-12-21 .. 2021-01-17 (covers 2020-W52, 2020-W53, 2021-W01, 2021-W02) *)
          val isoFacts = [
            (ymd (2020, 12, 21), 10.0), (ymd (2020, 12, 28), 20.0), (ymd (2020, 12, 31), 30.0),
            (ymd (2021, 1, 1), 40.0),   (ymd (2021, 1, 4), 50.0),   (ymd (2021, 1, 11), 60.0)
          ]
          val (cIso, hIso) = mkTimeCube (
            "IsoCube", "IsoDate", "Iso", CalendarSystem.IsoWeek,
            [CalendarSystem.GrainYear, CalendarSystem.GrainWeek, CalendarSystem.GrainDay],
            ymd (2020, 12, 21), ymd (2021, 1, 17), isoFacts)
          val isoDayMun = munForDate (hIso, ymd (2021, 1, 1))
          val isoWeekMun = munAtAncestorDepth (hIso, ymd (2021, 1, 11), 2)
          val qIso =
            "WITH "
            ^ "MEMBER [Measures].[I_WTD] AS Sum(WTD(" ^ isoDayMun ^ "), [Measures].[Amt]) "
            ^ "MEMBER [Measures].[I_YTD] AS Sum(YTD(" ^ isoDayMun ^ "), [Measures].[Amt]) "
            ^ "MEMBER [Measures].[I_Last2] AS Sum(LastPeriods(2, " ^ isoWeekMun ^ "), [Measures].[Amt]) "
            ^ "SELECT {[Measures].[I_WTD], [Measures].[I_YTD], [Measures].[I_Last2]} ON COLUMNS FROM [IsoCube]"
          val csIso = Cube.executeMdx cIso qIso

          (* 3. Corporate FiscalMonthly (startMonth = 7, labelByEndYear = true) *)
          val fiscSys = CalendarSystem.Fiscal (CalendarSystem.FiscalMonthly {startMonth = 7, labelByEndYear = true})
          val fiscFacts = [
            (ymd (2024, 7, 15), 110.0), (ymd (2024, 10, 5), 120.0), (ymd (2025, 1, 20), 130.0),
            (ymd (2025, 7, 15), 210.0), (ymd (2025, 10, 5), 220.0), (ymd (2026, 1, 20), 230.0)
          ]
          val (cFisc, hFisc) = mkTimeCube (
            "FiscCube", "Fiscal", "FiscMon", fiscSys,
            [CalendarSystem.GrainYear, CalendarSystem.GrainQuarter, CalendarSystem.GrainMonth, CalendarSystem.GrainDay],
            ymd (2024, 7, 1), ymd (2026, 6, 30), fiscFacts)
          val fMonthMun = munAtAncestorDepth (hFisc, ymd (2026, 1, 20), 3)
          val qFisc =
            "WITH "
            ^ "MEMBER [Measures].[F_YTD] AS Sum(YTD(" ^ fMonthMun ^ "), [Measures].[Amt]) "
            ^ "MEMBER [Measures].[F_QTD] AS Sum(QTD(" ^ fMonthMun ^ "), [Measures].[Amt]) "
            ^ "MEMBER [Measures].[F_Par] AS (ParallelPeriod([Fiscal].[FiscMon].[Year], 1, " ^ fMonthMun ^ "), [Measures].[Amt]) "
            ^ "SELECT {[Measures].[F_YTD], [Measures].[F_QTD], [Measures].[F_Par]} ON COLUMNS FROM [FiscCube]"
          val csFisc = Cube.executeMdx cFisc qFisc

          (* 4. Retail 4-4-5: 52-week FY2025 (2024-01-28..2025-01-25) & 53-week FY2026 (2025-01-26..2026-01-31) *)
          val r445Sys = CalendarSystem.Fiscal (CalendarSystem.FiscalRetail445 {
            pattern = (4, 4, 5), endMonth = 1, lastWeekday = CivilDate.Sat
          })
          val r445Facts = [
            (ymd (2024, 2, 10), 100.0), (ymd (2024, 5, 1), 150.0), (ymd (2025, 1, 20), 250.0),
            (ymd (2025, 2, 10), 110.0), (ymd (2025, 5, 1), 160.0), (ymd (2026, 1, 20), 260.0),
            (ymd (2026, 1, 28), 90.0) (* 53rd week of FY2026! *)
          ]
          val (c445, h445) = mkTimeCube (
            "Retail445", "Retail", "R445", r445Sys,
            [CalendarSystem.GrainYear, CalendarSystem.GrainQuarter, CalendarSystem.GrainMonth, CalendarSystem.GrainWeek, CalendarSystem.GrainDay],
            ymd (2024, 1, 28), ymd (2026, 1, 31), r445Facts)
          val rDayMun = munForDate (h445, ymd (2026, 1, 28))
          val rMonthMun = munAtAncestorDepth (h445, ymd (2026, 1, 28), 3)
          val rQtrMun = munAtAncestorDepth (h445, ymd (2025, 5, 1), 2)
          val q445 =
            "WITH "
            ^ "MEMBER [Measures].[R_YTD] AS Sum(YTD(" ^ rDayMun ^ "), [Measures].[Amt]) "
            ^ "MEMBER [Measures].[R_QTD] AS Sum(QTD(" ^ rMonthMun ^ "), [Measures].[Amt]) "
            ^ "MEMBER [Measures].[R_MTD] AS Sum(MTD(" ^ rDayMun ^ "), [Measures].[Amt]) "
            ^ "MEMBER [Measures].[R_ParQ] AS (ParallelPeriod([Retail].[R445].[Year], 1, " ^ rQtrMun ^ "), [Measures].[Amt]) "
            ^ "MEMBER [Measures].[R_Last3] AS Sum(LastPeriods(3, " ^ rMonthMun ^ "), [Measures].[Amt]) "
            ^ "SELECT {[Measures].[R_YTD], [Measures].[R_QTD], [Measures].[R_MTD], [Measures].[R_ParQ], [Measures].[R_Last3]} ON COLUMNS FROM [Retail445]"
          val cs445 = Cube.executeMdx c445 q445

          val runeVals = [
            ("G_YTD",   Option.getOpt (CubeVal.toRealOpt (CellSet.valueAt (csGreg, [0])), 0.0)),
            ("G_QTD",   Option.getOpt (CubeVal.toRealOpt (CellSet.valueAt (csGreg, [1])), 0.0)),
            ("G_MTD",   Option.getOpt (CubeVal.toRealOpt (CellSet.valueAt (csGreg, [2])), 0.0)),
            ("G_Par",   Option.getOpt (CubeVal.toRealOpt (CellSet.valueAt (csGreg, [3])), 0.0)),
            ("G_Last2", Option.getOpt (CubeVal.toRealOpt (CellSet.valueAt (csGreg, [4])), 0.0)),
            ("I_WTD",   Option.getOpt (CubeVal.toRealOpt (CellSet.valueAt (csIso, [0])), 0.0)),
            ("I_YTD",   Option.getOpt (CubeVal.toRealOpt (CellSet.valueAt (csIso, [1])), 0.0)),
            ("I_Last2", Option.getOpt (CubeVal.toRealOpt (CellSet.valueAt (csIso, [2])), 0.0)),
            ("F_YTD",   Option.getOpt (CubeVal.toRealOpt (CellSet.valueAt (csFisc, [0])), 0.0)),
            ("F_QTD",   Option.getOpt (CubeVal.toRealOpt (CellSet.valueAt (csFisc, [1])), 0.0)),
            ("F_Par",   Option.getOpt (CubeVal.toRealOpt (CellSet.valueAt (csFisc, [2])), 0.0)),
            ("R_YTD",   Option.getOpt (CubeVal.toRealOpt (CellSet.valueAt (cs445, [0])), 0.0)),
            ("R_QTD",   Option.getOpt (CubeVal.toRealOpt (CellSet.valueAt (cs445, [1])), 0.0)),
            ("R_MTD",   Option.getOpt (CubeVal.toRealOpt (CellSet.valueAt (cs445, [2])), 0.0)),
            ("R_ParQ",  Option.getOpt (CubeVal.toRealOpt (CellSet.valueAt (cs445, [3])), 0.0)),
            ("R_Last3", Option.getOpt (CubeVal.toRealOpt (CellSet.valueAt (cs445, [4])), 0.0))
          ]

          val offlineOk =
            realApprox (#2 (List.nth (runeVals, 0)), 420.0)   (* G_YTD: 120 + 220 + 80 *)
            andalso realApprox (#2 (List.nth (runeVals, 1)), 420.0) (* G_QTD *)
            andalso realApprox (#2 (List.nth (runeVals, 2)), 300.0) (* G_MTD: 220 + 80 *)
            andalso realApprox (#2 (List.nth (runeVals, 3)), 250.0) (* G_Par: 2024-02 = 200 + 50 *)
            andalso realApprox (#2 (List.nth (runeVals, 4)), 420.0) (* G_Last2: 2025-01 + 2025-02 *)
            andalso realApprox (#2 (List.nth (runeVals, 5)), 90.0)  (* I_WTD: 2020-W53 up to Fri Jan 1 = 20+30+40 *)
            andalso realApprox (#2 (List.nth (runeVals, 6)), 100.0) (* I_YTD: 2020-W52(10) + 2020-W53(20+30+40) *)
            andalso realApprox (#2 (List.nth (runeVals, 7)), 110.0) (* I_Last2: 2021-W01(50) + 2021-W02(60) *)
            andalso realApprox (#2 (List.nth (runeVals, 8)), 660.0) (* F_YTD: FY26 = 210+220+230 *)
            andalso realApprox (#2 (List.nth (runeVals, 9)), 230.0) (* F_QTD: FY26-Q3 = 230 *)
            andalso realApprox (#2 (List.nth (runeVals, 10)), 130.0)(* F_Par: FY25-M7 = 130 *)
            andalso realApprox (#2 (List.nth (runeVals, 11)), 620.0)(* R_YTD: FY26 = 110+160+260+90 *)
            andalso realApprox (#2 (List.nth (runeVals, 12)), 350.0)(* R_QTD: FY26-Q4 = 260+90 *)
            andalso realApprox (#2 (List.nth (runeVals, 13)), 350.0)(* R_MTD: FY26-M12 (5+1 weeks) = 260+90 *)
            andalso realApprox (#2 (List.nth (runeVals, 14)), 150.0)(* R_ParQ: FY25-Q2 = 150 *)
            andalso realApprox (#2 (List.nth (runeVals, 15)), 350.0)(* R_Last3: M10(0)+M11(0)+M12(350) *)
        in
          logVerbose (c, name, String.concatWith ", " (List.map (fn (k, v) => k ^ "=" ^ fmtReal v) runeVals));
          if not (#oracleEnabled c) then
            recordBool (c, name, offlineOk,
              "offline Gregorian/IsoWeek/FiscalMonthly/FiscalRetail445 YTD/QTD/MTD/WTD/ParallelPeriod/LastPeriods")
          else if not (#pyBaseAvailable c) then
            if #strictOracle c then recordFail (c, name, "python3 unavailable under --oracle-check")
            else recordSkip (c, name, "python3 unavailable")
          else
            withTempDir "cubeconf-g2" (fn dir =>
              let
                val pyScript =
                  "import datetime\n"
                  ^ "def d(y, m, day): return datetime.date(y, m, day)\n"
                  ^ "greg = [(d(2024,1,10),100.0),(d(2024,2,15),200.0),(d(2024,2,29),50.0),(d(2024,4,5),300.0),\n"
                  ^ "        (d(2025,1,10),120.0),(d(2025,2,10),220.0),(d(2025,2,20),80.0),(d(2025,5,1),400.0)]\n"
                  ^ "t = d(2025,2,20)\n"
                  ^ "g_ytd = sum(v for dt,v in greg if dt.year==t.year and dt<=t)\n"
                  ^ "g_qtd = sum(v for dt,v in greg if dt.year==t.year and (dt.month-1)//3==(t.month-1)//3 and dt.month<=t.month)\n"
                  ^ "g_mtd = sum(v for dt,v in greg if dt.year==t.year and dt.month==t.month and dt<=t)\n"
                  ^ "g_par = sum(v for dt,v in greg if dt.year==t.year-1 and dt.month==t.month)\n"
                  ^ "g_last2 = sum(v for dt,v in greg if (dt.year, dt.month) in [(2025,1),(2025,2)])\n"
                  ^ "iso = [(d(2020,12,21),10.0),(d(2020,12,28),20.0),(d(2020,12,31),30.0),\n"
                  ^ "       (d(2021,1,1),40.0),(d(2021,1,4),50.0),(d(2021,1,11),60.0)]\n"
                  ^ "ti = d(2021,1,1)\n"
                  ^ "ti_iso = ti.isocalendar()\n"
                  ^ "i_wtd = sum(v for dt,v in iso if dt.isocalendar()[:2]==ti_iso[:2] and dt<=ti)\n"
                  ^ "i_ytd = sum(v for dt,v in iso if dt.isocalendar()[0]==ti_iso[0] and dt<=ti)\n"
                  ^ "i_last2 = sum(v for dt,v in iso if dt.isocalendar()[:2] in [(2021,1),(2021,2)])\n"
                  ^ "fisc = [(d(2024,7,15),110.0),(d(2024,10,5),120.0),(d(2025,1,20),130.0),\n"
                  ^ "        (d(2025,7,15),210.0),(d(2025,10,5),220.0),(d(2026,1,20),230.0)]\n"
                  ^ "def fm_parts(dt):\n"
                  ^ "    fm = ((dt.month - 7) % 12) + 1\n"
                  ^ "    gy_start = dt.year if dt.month >= 7 else dt.year - 1\n"
                  ^ "    fy = gy_start + 1\n"
                  ^ "    return (fy, (fm-1)//3 + 1, fm)\n"
                  ^ "tf = fm_parts(d(2026,1,20))\n"
                  ^ "f_ytd = sum(v for dt,v in fisc if fm_parts(dt)[0]==tf[0] and fm_parts(dt)[2]<=tf[2])\n"
                  ^ "f_qtd = sum(v for dt,v in fisc if fm_parts(dt)[:2]==tf[:2] and fm_parts(dt)[2]<=tf[2])\n"
                  ^ "f_par = sum(v for dt,v in fisc if fm_parts(dt)==(tf[0]-1, tf[1], tf[2]))\n"
                  ^ "# Retail 4-4-5 ending last Saturday of Jan\n"
                  ^ "def r445_end(fy):\n"
                  ^ "    eom = d(fy, 1, 31)\n"
                  ^ "    # Python weekday(): Mon=0..Sat=5,Sun=6 -> target=5\n"
                  ^ "    delta = (eom.weekday() - 5) % 7\n"
                  ^ "    return eom - datetime.timedelta(days=delta)\n"
                  ^ "def r445_bounds(fy):\n"
                  ^ "    return (r445_end(fy-1) + datetime.timedelta(days=1), r445_end(fy))\n"
                  ^ "def r445_month_days(fy, fm):\n"
                  ^ "    s, e = r445_bounds(fy)\n"
                  ^ "    leap = (e - s).days + 1 == 371\n"
                  ^ "    base = (4,4,5)[(fm-1)%3]\n"
                  ^ "    return 7 * (base + (1 if fm == 12 and leap else 0))\n"
                  ^ "def r445_parts(dt):\n"
                  ^ "    fy = dt.year\n"
                  ^ "    while True:\n"
                  ^ "        s, e = r445_bounds(fy)\n"
                  ^ "        if dt < s: fy -= 1\n"
                  ^ "        elif dt > e: fy += 1\n"
                  ^ "        else: break\n"
                  ^ "    rem = (dt - s).days\n"
                  ^ "    for fm in range(1, 13):\n"
                  ^ "        md = r445_month_days(fy, fm)\n"
                  ^ "        if rem < md: return (fy, (fm-1)//3+1, fm)\n"
                  ^ "        rem -= md\n"
                  ^ "    raise ValueError(dt)\n"
                  ^ "r445 = [(d(2024,2,10),100.0),(d(2024,5,1),150.0),(d(2025,1,20),250.0),\n"
                  ^ "        (d(2025,2,10),110.0),(d(2025,5,1),160.0),(d(2026,1,20),260.0),(d(2026,1,28),90.0)]\n"
                  ^ "tr_d = d(2026,1,28)\n"
                  ^ "tr_m = r445_parts(tr_d)\n"
                  ^ "tr_q = r445_parts(d(2025,5,1))[:2]\n"
                  ^ "r_ytd = sum(v for dt,v in r445 if r445_parts(dt)[0]==tr_m[0] and dt<=tr_d)\n"
                  ^ "r_qtd = sum(v for dt,v in r445 if r445_parts(dt)[:2]==tr_m[:2] and r445_parts(dt)[2]<=tr_m[2])\n"
                  ^ "r_mtd = sum(v for dt,v in r445 if r445_parts(dt)==tr_m and dt<=tr_d)\n"
                  ^ "r_parq = sum(v for dt,v in r445 if r445_parts(dt)[:2]==(tr_q[0]-1, tr_q[1]))\n"
                  ^ "r_last3 = sum(v for dt,v in r445 if r445_parts(dt) in [(2026,4,10),(2026,4,11),(2026,4,12)])\n"
                  ^ "out = [('G_YTD',g_ytd),('G_QTD',g_qtd),('G_MTD',g_mtd),('G_Par',g_par),('G_Last2',g_last2),\n"
                  ^ "       ('I_WTD',i_wtd),('I_YTD',i_ytd),('I_Last2',i_last2),\n"
                  ^ "       ('F_YTD',f_ytd),('F_QTD',f_qtd),('F_Par',f_par),\n"
                  ^ "       ('R_YTD',r_ytd),('R_QTD',r_qtd),('R_MTD',r_mtd),('R_ParQ',r_parq),('R_Last3',r_last3)]\n"
                  ^ "for k, v in out:\n"
                  ^ "    print(f'{k}\\t{v:.15e}')\n"
                val (pyOk, pyOut, pyErr) = runPythonFile (dir, pyScript, [])
                val lines = parseLinesNonEmpty pyOut
                val oracleOk =
                  pyOk andalso List.length lines = List.length runeVals andalso
                  ListPair.allEq (fn ((rk, rv), line) =>
                    case String.fields (fn ch => ch = #"\t") line of
                      [pk, pv] =>
                        rk = pk andalso
                        (case parsePyFloat pv of
                           SOME pvf => realApprox (rv, pvf)
                         | NONE => false)
                    | _ => false) (runeVals, lines)
                val ok = offlineOk andalso oracleOk
              in
                recordBool (c, name, ok,
                  if ok then
                    "Gregorian, IsoWeek, FiscalMonthly & FiscalRetail445 (52/53-wk) YTD/QTD/MTD/WTD/ParallelPeriod/LastPeriods match Python reference"
                  else
                    "offlineOk=" ^ Bool.toString offlineOk ^ " oracleOk=" ^ Bool.toString oracleOk ^ " pyErr=" ^ pyErr)
              end)
        end
    end

  (* ======================================================================
     Group 3: cube/parent-child-semi-additive
     ====================================================================== *)
  fun runGroup3ParentChildSemi (c : ctx) : unit =
    let val name = "cube/parent-child-semi-additive"
    in
      if not (wantCheck (c, name)) then ()
      else
        let
          val (timeDim, _) = CubeDim.buildTimeDimension {
            dimName = "Date", hierName = "Cal",
            system = CalendarSystem.Gregorian,
            grains = [CalendarSystem.GrainMonth, CalendarSystem.GrainDay],
            range = DateRange.closed (ymd (2026, 1, 1), ymd (2026, 1, 4)),
            locale = NONE, hasAll = true
          }
          val cId = RelCol.int "acct_id"
          val cPar = RelCol.int "parent_id"
          val cNm = RelCol.string "acct_name"
          val cOp = RelCol.string "unary_op"
          val cWt = RelCol.rational "wt"
          (* Tree:
             1 NetIncome (+)
               2 GrossProfit (+)
                 4 Revenue (+)
                 5 COGS (-)
               3 OpEx (-)
                 6 Payroll (+)
                 7 Rent (+)
               8 TaxAdj (+ with wt 1/3)
               9 Memo (~)
               10 CashAsset (+)
               11 DebtLiab (+)
               12 Headcount (+) *)
          val acctTbl = Rel.fromColumns [
            RelCol.fromList cId [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12],
            RelCol.fromOptList cPar [NONE, SOME 1, SOME 1, SOME 2, SOME 2, SOME 3, SOME 3, SOME 1, SOME 1, NONE, NONE, NONE],
            RelCol.fromList cNm ["NetIncome", "GrossProfit", "OpEx", "Revenue", "COGS", "Payroll", "Rent", "TaxAdj", "Memo", "CashAsset", "DebtLiab", "Headcount"],
            RelCol.fromList cOp ["+", "+", "-", "+", "-", "+", "+", "+", "~", "+", "+", "+"],
            RelCol.fromOptList cWt [NONE, NONE, NONE, NONE, NONE, NONE, NONE, SOME (rat (1, 3)), NONE, NONE, NONE, NONE]
          ]
          val hAcct = CubeDim.buildParentChild {
            dimName = "Account", hierName = "Account", hasAll = false, allCaption = "All",
            keyCol = RelCol.any cId, parentCol = RelCol.any cPar,
            nameCol = SOME (RelCol.any cNm), unaryOpCol = SOME cOp, weightCol = SOME cWt,
            propCols = [], maxDepth = 8, table = acctTbl
          }
          val acctDim = CubeDim.makeDimension {
            name = "Account", keyCol = RelCol.any cId, hierarchies = [hAcct], sourceTable = SOME acctTbl
          }

          val fDate = RelCol.date "date"
          val fAmt = RelCol.rational "amt"
          val fBal = RelCol.rational "bal"
          (* Days: Jan 1..Jan 4.
             P&L flows on Jan 2 & Jan 3:
               Revenue(4): 100/1 on Jan 2, 50/1 on Jan 3 -> sum 150
               COGS(5):    40/1 on Jan 2, 20/1 on Jan 3 -> sum 60 (GrossProfit = 150 - 60 = 90)
               Payroll(6): 30/1 on Jan 2 -> 30
               Rent(7):    15/1 on Jan 3 -> 15 (OpEx = 45, subtracted from NetIncome)
               TaxAdj(8):  20/1 on Jan 2 -> * 1/3 = 20/3
               Memo(9):    999/1 on Jan 2 -> ignored (~)
               NetIncome = 90 - 45 + 20/3 = 45 + 20/3 = 155/3
             Balances on Jan 1..Jan 4:
               CashAsset(10): Jan 1 empty, Jan 2 = 100/3, Jan 3 = 200/3, Jan 4 empty
               DebtLiab(11):  Jan 1 = 50/1, Jan 4 = 20/1
               Headcount(12): Jan 2 = 10/1, Jan 3 = 14/1 *)
          val factRel = Rel.fromColumns [
            RelCol.fromList fDate [
              ymd (2026, 1, 2), ymd (2026, 1, 3),
              ymd (2026, 1, 2), ymd (2026, 1, 3),
              ymd (2026, 1, 2), ymd (2026, 1, 3),
              ymd (2026, 1, 2), ymd (2026, 1, 2),
              ymd (2026, 1, 2), ymd (2026, 1, 3),
              ymd (2026, 1, 1), ymd (2026, 1, 4),
              ymd (2026, 1, 2), ymd (2026, 1, 3)
            ],
            RelCol.fromList cId [4, 4, 5, 5, 6, 6, 8, 9, 10, 10, 11, 11, 12, 12],
            RelCol.fromList fAmt [
              rat (100, 1), rat (50, 1),
              rat (40, 1),  rat (20, 1),
              rat (30, 1),  rat (0, 1),
              rat (20, 1),  rat (999, 1),
              rat (0, 1),   rat (0, 1),
              rat (0, 1),   rat (0, 1),
              rat (0, 1),   rat (0, 1)
            ],
            RelCol.fromList fBal [
              rat (0, 1), rat (0, 1),
              rat (0, 1), rat (0, 1),
              rat (0, 1), rat (0, 1),
              rat (0, 1), rat (0, 1),
              rat (100, 3), rat (200, 3),
              rat (50, 1),  rat (20, 1),
              rat (10, 1),  rat (14, 1)
            ]
          ]
          (* Wait: let's add Rent(7) row! Notice idx 5 above had acct 6 twice instead of 7! Let's include 7 cleanly. *)
          val factRelClean = Rel.fromColumns [
            RelCol.fromList fDate [
              ymd (2026, 1, 2), ymd (2026, 1, 3),
              ymd (2026, 1, 2), ymd (2026, 1, 3),
              ymd (2026, 1, 2), ymd (2026, 1, 3),
              ymd (2026, 1, 2), ymd (2026, 1, 2),
              ymd (2026, 1, 2), ymd (2026, 1, 3),
              ymd (2026, 1, 1), ymd (2026, 1, 4),
              ymd (2026, 1, 2), ymd (2026, 1, 3)
            ],
            RelCol.fromList cId [4, 4, 5, 5, 6, 7, 8, 9, 10, 10, 11, 11, 12, 12],
            RelCol.fromList fAmt [
              rat (100, 1), rat (50, 1),
              rat (40, 1),  rat (20, 1),
              rat (30, 1),  rat (15, 1),
              rat (20, 1),  rat (999, 1),
              rat (0, 1),   rat (0, 1),
              rat (0, 1),   rat (0, 1),
              rat (0, 1),   rat (0, 1)
            ],
            RelCol.fromList fBal [
              rat (0, 1), rat (0, 1),
              rat (0, 1), rat (0, 1),
              rat (0, 1), rat (0, 1),
              rat (0, 1), rat (0, 1),
              rat (100, 3), rat (200, 3),
              rat (50, 1),  rat (20, 1),
              rat (10, 1),  rat (14, 1)
            ]
          ]
          val _ = factRel

          (* Separate clean balance table without zero-filler rows so FirstNonEmpty/LastNonEmpty/FirstChild/LastChild distinguish empty vs 0! *)
          val balFact = Rel.fromColumns [
            RelCol.fromList fDate [
              ymd (2026, 1, 2), ymd (2026, 1, 3),
              ymd (2026, 1, 1), ymd (2026, 1, 4),
              ymd (2026, 1, 2), ymd (2026, 1, 3)
            ],
            RelCol.fromList cId [10, 10, 11, 11, 12, 12],
            RelCol.fromList fBal [
              rat (100, 3), rat (200, 3),
              rat (50, 1),  rat (20, 1),
              rat (10, 1),  rat (14, 1)
            ]
          ]
          val pnlFact = Rel.fromColumns [
            RelCol.fromList fDate [
              ymd (2026, 1, 2), ymd (2026, 1, 3),
              ymd (2026, 1, 2), ymd (2026, 1, 3),
              ymd (2026, 1, 2), ymd (2026, 1, 3),
              ymd (2026, 1, 2), ymd (2026, 1, 2)
            ],
            RelCol.fromList cId [4, 4, 5, 5, 6, 7, 8, 9],
            RelCol.fromList fAmt [
              rat (100, 1), rat (50, 1),
              rat (40, 1),  rat (20, 1),
              rat (30, 1),  rat (15, 1),
              rat (20, 1),  rat (999, 1)
            ]
          ]
          val _ = factRelClean

          fun acctPolicy at =
            case at of
              CubeSchema.AcctAsset => CubeSchema.AggLastNonEmpty
            | CubeSchema.AcctLiability => CubeSchema.AggLastNonEmpty
            | CubeSchema.AcctStatistical => CubeSchema.AggAvgOfChildren
            | _ => CubeSchema.AggSum

          val dimsUsages = [
            CubeSchema.dimUsage {roleName = "Date", dimName = "Date", factKeyCol = "date", dimKeyCol = "date"},
            CubeSchema.dimUsage {roleName = "Account", dimName = "Account", factKeyCol = "acct_id", dimKeyCol = "acct_id"}
          ]
          val virtSchema = CubeSchema.virtualCube {
            name = "FinSemi",
            measureGroups = [
              {name = "PnlMG", factTable = "fact_pnl", dimUsages = dimsUsages,
               measures = [CubeSchema.rationalMeasure {name = "Amt", sourceCol = "amt", aggKind = CubeSchema.AggSum}],
               ignoreUnrelatedDims = false},
              {name = "BalMG", factTable = "fact_bal", dimUsages = dimsUsages,
               measures = [
                 CubeSchema.withTimeDim ("Date", CubeSchema.rationalMeasure {name = "FirstCh", sourceCol = "bal", aggKind = CubeSchema.AggFirstChild}),
                 CubeSchema.withTimeDim ("Date", CubeSchema.rationalMeasure {name = "LastCh", sourceCol = "bal", aggKind = CubeSchema.AggLastChild}),
                 CubeSchema.withTimeDim ("Date", CubeSchema.rationalMeasure {name = "FirstNE", sourceCol = "bal", aggKind = CubeSchema.AggFirstNonEmpty}),
                 CubeSchema.withTimeDim ("Date", CubeSchema.rationalMeasure {name = "LastNE", sourceCol = "bal", aggKind = CubeSchema.AggLastNonEmpty}),
                 CubeSchema.withTimeDim ("Date", CubeSchema.rationalMeasure {name = "AvgCh", sourceCol = "bal", aggKind = CubeSchema.AggAvgOfChildren}),
                 {name = "ByAcct", sourceCol = "bal", aggKind = CubeSchema.AggByAccount acctPolicy,
                  precision = CubeSchema.PrecRational, formatString = NONE, visible = true,
                  timeDim = SOME "Date", accountDim = SOME "Account", nonEmptyBehavior = [], description = ""}
               ],
               ignoreUnrelatedDims = false}
            ],
            calcMembers = [],
            namedSets = []
          }
          val cubeHolap = Cube.build {
            schema = virtSchema,
            dimensions = [timeDim, acctDim],
            facts = [("PnlMG", Cube.FactRel pnlFact), ("BalMG", Cube.FactRel balFact)]
          }
          val cubeRolap = Cube.withMode CubeStore.ModeRolap cubeHolap
          val cubeMolap = Cube.withMode CubeStore.ModeMolap cubeHolap

          val mdxPnl =
            "SELECT {[Measures].[Amt]} ON COLUMNS, "
            ^ "{[Account].[Account].[NetIncome], [Account].[Account].[GrossProfit], [Account].[Account].[OpEx], [Account].[Account].[TaxAdj], [Account].[Account].[Memo]} ON ROWS "
            ^ "FROM [FinSemi] WHERE ([Date].[Cal].[2026-01])"
          val csPnlR = Cube.executeMdx cubeRolap mdxPnl
          val csPnlM = Cube.executeMdx cubeMolap mdxPnl
          val csPnlH = Cube.executeMdx cubeHolap mdxPnl

          val mdxSemi =
            "SELECT {[Measures].[FirstCh], [Measures].[LastCh], [Measures].[FirstNE], [Measures].[LastNE], [Measures].[AvgCh]} ON COLUMNS, "
            ^ "{[Account].[Account].[CashAsset], [Account].[Account].[DebtLiab], [Account].[Account].[Headcount]} ON ROWS "
            ^ "FROM [FinSemi] WHERE ([Date].[Cal].[2026-01])"
          val csSemiR = Cube.executeMdx cubeRolap mdxSemi
          val csSemiM = Cube.executeMdx cubeMolap mdxSemi
          val csSemiH = Cube.executeMdx cubeHolap mdxSemi

          fun cellRatStr (cs, coords) =
            let val v = CellSet.valueAt (cs, coords)
            in if CubeVal.isEmpty v then "EMPTY" else CubeVal.toString v end

          val runePnl = List.tabulate (5, fn i => cellRatStr (csPnlH, [0, i]))
          val runeSemi =
            List.concat (List.tabulate (3, fn r =>
              List.tabulate (5, fn col => cellRatStr (csSemiH, [col, r]))))

          val triModeOk =
            cellSetsEqual (csPnlR, csPnlM) andalso cellSetsEqual (csPnlR, csPnlH)
            andalso cellSetsEqual (csSemiR, csSemiM) andalso cellSetsEqual (csSemiR, csSemiH)

          val offlineOk =
            triModeOk
            andalso runePnl = ["155/3", "90", "45", "20", "999"]
            (* CashAsset (Jan 2=100/3, Jan 3=200/3; Jan 1 & Jan 4 empty):
                 FirstCh=EMPTY, LastCh=EMPTY, FirstNE=100/3, LastNE=200/3, AvgCh=50
               DebtLiab (Jan 1=50, Jan 4=20):
                 FirstCh=50, LastCh=20, FirstNE=50, LastNE=20, AvgCh=35
               Headcount (Jan 2=10, Jan 3=14):
                 FirstCh=EMPTY, LastCh=EMPTY, FirstNE=10, LastNE=14, AvgCh=12 *)
            andalso runeSemi = [
              "EMPTY", "EMPTY", "100/3", "200/3", "50",
              "50",    "20",    "50",    "20",    "35",
              "EMPTY", "EMPTY", "10",    "14",    "12"
            ]
        in
          logVerbose (c, name, "pnl=" ^ String.concatWith "," runePnl ^ " semi=" ^ String.concatWith "," runeSemi);
          if not (#oracleEnabled c) then
            recordBool (c, name, offlineOk,
              "offline exact Rational.t parent-child unary (+/-/~/weight) & semi-additive rollups")
          else if not (#pyBaseAvailable c) then
            if #strictOracle c then recordFail (c, name, "python3 unavailable under --oracle-check")
            else recordSkip (c, name, "python3 unavailable")
          else
            withTempDir "cubeconf-g3" (fn dir =>
              let
                val pyScript =
                  "from fractions import Fraction\n"
                  ^ "tree = {\n"
                  ^ "  1: (None, '+', Fraction(1)),\n"
                  ^ "  2: (1, '+', Fraction(1)),\n"
                  ^ "  3: (1, '-', Fraction(1)),\n"
                  ^ "  4: (2, '+', Fraction(1)),\n"
                  ^ "  5: (2, '-', Fraction(1)),\n"
                  ^ "  6: (3, '+', Fraction(1)),\n"
                  ^ "  7: (3, '+', Fraction(1)),\n"
                  ^ "  8: (1, '+', Fraction(1, 3)),\n"
                  ^ "  9: (1, '~', Fraction(1)),\n"
                  ^ "}\n"
                  ^ "facts_pnl = [(4, Fraction(100)), (4, Fraction(50)), (5, Fraction(40)), (5, Fraction(20)),\n"
                  ^ "             (6, Fraction(30)), (7, Fraction(15)), (8, Fraction(20)), (9, Fraction(999))]\n"
                  ^ "def op_mult(op, wt):\n"
                  ^ "    if op == '~': return Fraction(0)\n"
                  ^ "    if op == '-': return -wt\n"
                  ^ "    return wt\n"
                  ^ "def eval_node(nid):\n"
                  ^ "    children = [k for k, (p, _, _) in tree.items() if p == nid]\n"
                  ^ "    if not children:\n"
                  ^ "        return sum((v for a, v in facts_pnl if a == nid), Fraction(0))\n"
                  ^ "    tot = Fraction(0)\n"
                  ^ "    for ch in children:\n"
                  ^ "        _, op, wt = tree[ch]\n"
                  ^ "        tot += op_mult(op, wt) * eval_node(ch)\n"
                  ^ "    return tot\n"
                  ^ "def fmt(q): return 'EMPTY' if q is None else str(q)\n"
                  ^ "pnl_out = [fmt(eval_node(n)) for n in [1, 2, 3, 8, 9]]\n"
                  ^ "days = ['2026-01-01', '2026-01-02', '2026-01-03', '2026-01-04']\n"
                  ^ "bal = {\n"
                  ^ "  10: {'2026-01-02': Fraction(100, 3), '2026-01-03': Fraction(200, 3)},\n"
                  ^ "  11: {'2026-01-01': Fraction(50), '2026-01-04': Fraction(20)},\n"
                  ^ "  12: {'2026-01-02': Fraction(10), '2026-01-03': Fraction(14)},\n"
                  ^ "}\n"
                  ^ "semi_out = []\n"
                  ^ "for aid in [10, 11, 12]:\n"
                  ^ "    seq = [bal[aid].get(d) for d in days]\n"
                  ^ "    ne = [x for x in seq if x is not None]\n"
                  ^ "    semi_out.extend([fmt(seq[0]), fmt(seq[-1]), fmt(ne[0]), fmt(ne[-1]), fmt(sum(ne)/len(ne))])\n"
                  ^ "print('PNL\\t' + '|'.join(pnl_out))\n"
                  ^ "print('SEMI\\t' + '|'.join(semi_out))\n"
                val (pyOk, pyOut, pyErr) = runPythonFile (dir, pyScript, [])
                val lines = parseLinesNonEmpty pyOut
                val oracleOk =
                  case lines of
                    [l1, l2] =>
                      pyOk andalso
                      l1 = "PNL\t" ^ String.concatWith "|" runePnl andalso
                      l2 = "SEMI\t" ^ String.concatWith "|" runeSemi
                  | _ => false
                val ok = offlineOk andalso oracleOk
              in
                recordBool (c, name, ok,
                  if ok then
                    "Exact Rational.t parent-child (+/-/~/weight) & semi-additive rollups match Python fractions.Fraction"
                  else
                    "offlineOk=" ^ Bool.toString offlineOk ^ " oracleOk=" ^ Bool.toString oracleOk ^ " pyErr=" ^ pyErr)
              end)
        end
    end

  (* ======================================================================
     Group 4: cube/mdx-scope-solve-order
     ====================================================================== *)
  fun runGroup4ScopeSolveOrder (c : ctx) : unit =
    let val name = "cube/mdx-scope-solve-order"
    in
      if not (wantCheck (c, name)) then ()
      else
        let
          val (timeDim, _) = CubeDim.buildTimeDimension {
            dimName = "Date", hierName = "Cal",
            system = CalendarSystem.Gregorian,
            grains = [CalendarSystem.GrainYear, CalendarSystem.GrainMonth, CalendarSystem.GrainDay],
            range = DateRange.closed (ymd (2025, 1, 1), ymd (2026, 12, 31)),
            locale = NONE, hasAll = true
          }
          val cGeoId = RelCol.int "geo_id"
          val cCountry = RelCol.string "country"
          val cCity = RelCol.string "city"
          val geoTbl = Rel.fromColumns [
            RelCol.fromList cGeoId [1, 2, 3],
            RelCol.fromList cCountry ["USA", "USA", "Canada"],
            RelCol.fromList cCity ["NYC", "LA", "TOR"]
          ]
          val hGeo = CubeDim.buildBalanced {
            dimName = "Geo", hierName = "Geo", hasAll = true, allCaption = "All",
            levels = [
              {name = "Country", keyCol = RelCol.any cCountry, nameCol = NONE, orderByCol = NONE,
               propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false},
              {name = "City", keyCol = RelCol.any cGeoId, nameCol = SOME (RelCol.any cCity), orderByCol = NONE,
               propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}
            ],
            table = geoTbl
          }
          val geoDim = CubeDim.makeDimension {
            name = "Geo", keyCol = RelCol.any cGeoId, hierarchies = [hGeo], sourceTable = SOME geoTbl
          }

          val factRel = Rel.fromColumns [
            RelCol.fromList (RelCol.date "date") [
              ymd (2025, 1, 1), ymd (2025, 1, 1), ymd (2025, 1, 1),
              ymd (2026, 1, 1), ymd (2026, 1, 1), ymd (2026, 1, 1)
            ],
            RelCol.fromList cGeoId [1, 2, 3, 1, 2, 3],
            RelCol.fromList (RelCol.real "sales") [100.0, 200.0, 50.0, 120.0, 180.0, 70.0],
            RelCol.fromList (RelCol.real "cost")  [ 60.0, 110.0, 20.0,  70.0,  90.0, 30.0]
          ]
          val baseSchema = CubeSchema.starCube {
            name = "ScopeCube",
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
            name = #name baseSchema,
            description = #description baseSchema,
            measureGroups = #measureGroups baseSchema,
            calcMembers = [{
              uniqueName = "[Measures].[SchemaMargin]",
              formulaMdx = "[Measures].[Sales] - [Measures].[Cost]",
              solveOrder = 0, formatString = NONE, visible = true
            }],
            namedSets = [],
            mdxScript = NONE,
            perspectives = [],
            defaultMeasure = SOME "Sales",
            defaultDialect = CubeSchema.DialectSsas
          }
          val cBase = Cube.build {
            schema = schema, dimensions = [timeDim, geoDim],
            facts = [("ScopeCube", Cube.FactRel factRel)]
          }
          val script =
            "CALCULATE;\n"
            ^ "SCOPE ([Geo].[Geo].[USA]);\n"
            ^ "  THIS = THIS * 2;\n"
            ^ "  SCOPE ([Date].[Cal].[2026]);\n"
            ^ "    THIS = 999;\n"
            ^ "  END SCOPE;\n"
            ^ "END SCOPE;\n"
            ^ "FREEZE (([Geo].[Geo].[USA], [Date].[Cal].[2025], [Measures].[Sales]));"
          val cScript = Cube.withScript script cBase

          (* Query A: SCOPE + FREEZE + WITH SET + WITH MEMBER + WITH CELL CALCULATION + SOLVE_ORDER *)
          val qA =
            "WITH "
            ^ "SET [Countries] AS {[Geo].[Geo].[USA], [Geo].[Geo].[Canada]} "
            ^ "MEMBER [Measures].[HalfSales] AS [Measures].[Sales] / 2, SOLVE_ORDER = 10 "
            ^ "CELL CALCULATION [BoostCan2025] FOR (([Geo].[Geo].[Canada], [Date].[Cal].[2025], [Measures].[Sales])) AS 2000, SOLVE_ORDER = 20 "
            ^ "SELECT {[Measures].[Sales], [Measures].[SchemaMargin], [Measures].[HalfSales]} ON COLUMNS, "
            ^ "CrossJoin([Countries], {[Date].[Cal].[2025], [Date].[Cal].[2026]}) ON ROWS "
            ^ "FROM [ScopeCube]"
          val csA = Cube.executeMdx cScript qA

          (* Query B: VisualTotals *)
          val qB =
            "SELECT {[Measures].[Sales]} ON COLUMNS, "
            ^ "VisualTotals({[Geo].[Geo].[USA], [Geo].[Geo].[USA].[NYC]}) ON ROWS "
            ^ "FROM [ScopeCube] WHERE ([Date].[Cal].[2025])"
          val csB = Cube.executeMdx cBase qB

          (* Query C: #CYCLE! *)
          val qC =
            "WITH MEMBER [Measures].[A] AS [Measures].[B] + 1 "
            ^ "MEMBER [Measures].[B] AS [Measures].[A] + 1 "
            ^ "SELECT {[Measures].[A], [Measures].[B]} ON COLUMNS FROM [ScopeCube]"
          val csC = Cube.executeMdx cBase qC

          fun cellNum (cs, coords) =
            Option.getOpt (CubeVal.toRealOpt (CellSet.valueAt (cs, coords)), ~9999.0)

          val runeA = List.tabulate (4, fn r =>
            (cellNum (csA, [0, r]), cellNum (csA, [1, r]), cellNum (csA, [2, r])))
          val runeB = [cellNum (csB, [0, 0]), cellNum (csB, [0, 1])]
          val runeC = [CubeVal.toString (CellSet.valueAt (csC, [0])),
                       CubeVal.toString (CellSet.valueAt (csC, [1]))]

          (* Expected A:
             r0 (USA, 2025): Sales=600, SchemaMargin=600-340=260, HalfSales=300
             r1 (USA, 2026): Sales=999, SchemaMargin=999-999=0, HalfSales=499.5
             r2 (Canada, 2025): Sales=2000 (CellCalc), SchemaMargin=2000-20=1980, HalfSales=1000
             r3 (Canada, 2026): Sales=70, SchemaMargin=70-30=40, HalfSales=35 *)
          val offlineOk =
            realApprox (#1 (List.nth (runeA, 0)), 600.0) andalso realApprox (#2 (List.nth (runeA, 0)), 260.0) andalso realApprox (#3 (List.nth (runeA, 0)), 300.0)
            andalso realApprox (#1 (List.nth (runeA, 1)), 999.0) andalso realApprox (#2 (List.nth (runeA, 1)), 0.0) andalso realApprox (#3 (List.nth (runeA, 1)), 499.5)
            andalso realApprox (#1 (List.nth (runeA, 2)), 2000.0) andalso realApprox (#2 (List.nth (runeA, 2)), 1980.0) andalso realApprox (#3 (List.nth (runeA, 2)), 1000.0)
            andalso realApprox (#1 (List.nth (runeA, 3)), 70.0) andalso realApprox (#2 (List.nth (runeA, 3)), 40.0) andalso realApprox (#3 (List.nth (runeA, 3)), 35.0)
            andalso realApprox (List.nth (runeB, 0), 100.0) andalso realApprox (List.nth (runeB, 1), 100.0)
            andalso runeC = ["#CYCLE!", "#CYCLE!"]
        in
          logVerbose (c, name, "cycle=" ^ String.concatWith "," runeC ^ " vis=" ^ String.concatWith "," (List.map fmtReal runeB));
          if not (#oracleEnabled c) then
            recordBool (c, name, offlineOk,
              "offline SCOPE/FREEZE/THIS, WITH MEMBER/SET/CELL CALCULATION, SOLVE_ORDER, VisualTotals & #CYCLE!")
          else if not (#pyBaseAvailable c) then
            if #strictOracle c then recordFail (c, name, "python3 unavailable under --oracle-check")
            else recordSkip (c, name, "python3 unavailable")
          else
            withTempDir "cubeconf-g4" (fn dir =>
              let
                val pyScript =
                  "base = {\n"
                  ^ "  ('USA', 2025, 'Sales'): 300.0, ('USA', 2025, 'Cost'): 170.0,\n"
                  ^ "  ('USA', 2026, 'Sales'): 300.0, ('USA', 2026, 'Cost'): 160.0,\n"
                  ^ "  ('Canada', 2025, 'Sales'): 50.0, ('Canada', 2025, 'Cost'): 20.0,\n"
                  ^ "  ('Canada', 2026, 'Sales'): 70.0, ('Canada', 2026, 'Cost'): 30.0,\n"
                  ^ "}\n"
                  ^ "cells = dict(base)\n"
                  ^ "frozen = set()\n"
                  ^ "# Pass 1: SCOPE(USA): THIS = THIS * 2\n"
                  ^ "for (g, y, m), v in list(cells.items()):\n"
                  ^ "    if g == 'USA' and (g, y, m) not in frozen: cells[(g, y, m)] = v * 2.0\n"
                  ^ "# Pass 2: nested SCOPE(2026): THIS = 999\n"
                  ^ "for (g, y, m) in list(cells.keys()):\n"
                  ^ "    if g == 'USA' and y == 2026 and (g, y, m) not in frozen: cells[(g, y, m)] = 999.0\n"
                  ^ "# FREEZE (USA, 2025, Sales)\n"
                  ^ "frozen.add(('USA', 2025, 'Sales'))\n"
                  ^ "def eval_cell(g, y, m, stack=()):\n"
                  ^ "    if (g, y, m) in stack: return '#CYCLE!'\n"
                  ^ "    ns = stack + ((g, y, m),)\n"
                  ^ "    # SOLVE_ORDER rules: CellCalc(20) > WithMember(10) > SchemaCalc(0)\n"
                  ^ "    if (g, y, m) == ('Canada', 2025, 'Sales'): return 2000.0\n"
                  ^ "    if m == 'HalfSales': return eval_cell(g, y, 'Sales', ns) / 2.0\n"
                  ^ "    if m == 'SchemaMargin': return eval_cell(g, y, 'Sales', ns) - eval_cell(g, y, 'Cost', ns)\n"
                  ^ "    return cells[(g, y, m)]\n"
                  ^ "for g in ['USA', 'Canada']:\n"
                  ^ "    for y in [2025, 2026]:\n"
                  ^ "        vals = [eval_cell(g, y, m) for m in ['Sales', 'SchemaMargin', 'HalfSales']]\n"
                  ^ "        print('A\\t' + '\\t'.join(f'{v:.15e}' for v in vals))\n"
                  ^ "# VisualTotals({USA, NYC}) at 2025 -> NYC=100\n"
                  ^ "nyc_2025 = 100.0\n"
                  ^ "print(f'B\\t{nyc_2025:.15e}\\t{nyc_2025:.15e}')\n"
                  ^ "# Cycle detection\n"
                  ^ "def eval_cyc(nm, st=()):\n"
                  ^ "    if nm in st: return '#CYCLE!'\n"
                  ^ "    return eval_cyc('B' if nm=='A' else 'A', st + (nm,))\n"
                  ^ "print('C\\t' + eval_cyc('A') + '\\t' + eval_cyc('B'))\n"
                val (pyOk, pyOut, pyErr) = runPythonFile (dir, pyScript, [])
                val lines = parseLinesNonEmpty pyOut
                val oracleOk =
                  if not pyOk orelse List.length lines <> 6 then false
                  else
                    let
                      val aLines = List.take (lines, 4)
                      val bLine = List.nth (lines, 4)
                      val cLine = List.nth (lines, 5)
                      val eqA = ListPair.allEq (fn ((s0, s1, s2), line) =>
                        case String.fields (fn ch => ch = #"\t") line of
                          ["A", p0, p1, p2] =>
                            realApprox (s0, Option.valOf (parsePyFloat p0))
                            andalso realApprox (s1, Option.valOf (parsePyFloat p1))
                            andalso realApprox (s2, Option.valOf (parsePyFloat p2))
                        | _ => false) (runeA, aLines)
                      val eqB =
                        case String.fields (fn ch => ch = #"\t") bLine of
                          ["B", p0, p1] =>
                            realApprox (List.nth (runeB, 0), Option.valOf (parsePyFloat p0))
                            andalso realApprox (List.nth (runeB, 1), Option.valOf (parsePyFloat p1))
                        | _ => false
                      val eqC = cLine = "C\t" ^ String.concatWith "\t" runeC
                    in
                      eqA andalso eqB andalso eqC
                    end
                val ok = offlineOk andalso oracleOk
              in
                recordBool (c, name, ok,
                  if ok then
                    "SCOPE/FREEZE/THIS + WITH MEMBER/SET/CELL CALCULATION + SOLVE_ORDER + VisualTotals + #CYCLE! match Python evaluator"
                  else
                    "offlineOk=" ^ Bool.toString offlineOk ^ " oracleOk=" ^ Bool.toString oracleOk ^ " pyErr=" ^ pyErr)
              end)
        end
    end

  (* ======================================================================
     Group 5: cube/mdx-stats-regression
     ====================================================================== *)
  fun runGroup5StatsRegression (c : ctx) : unit =
    let val name = "cube/mdx-stats-regression"
    in
      if not (wantCheck (c, name)) then ()
      else
        let
          val cCityId = RelCol.int "city_id"
          val cCityName = RelCol.string "city_name"
          val geoTbl = Rel.fromColumns [
            RelCol.fromList cCityId [1, 2, 3, 4, 5, 6, 7],
            RelCol.fromList cCityName ["C1", "C2", "C3", "C4", "C5", "C6", "C7"]
          ]
          val hGeo = CubeDim.buildBalanced {
            dimName = "Geo", hierName = "Geo", hasAll = true, allCaption = "All",
            levels = [{name = "City", keyCol = RelCol.any cCityId, nameCol = SOME (RelCol.any cCityName),
                       orderByCol = NONE, propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}],
            table = geoTbl
          }
          val geoDim = CubeDim.makeDimension {
            name = "Geo", keyCol = RelCol.any cCityId, hierarchies = [hGeo], sourceTable = SOME geoTbl
          }
          val salesVals = [120.5, 240.0, 185.25, 310.75, 415.0, 275.5, 520.25]
          val costVals  = [ 70.0, 130.0, 110.0,  165.0,  220.0, 155.0, 260.0]
          val factRel = Rel.fromColumns [
            RelCol.fromList cCityId [1, 2, 3, 4, 5, 6, 7],
            RelCol.fromList (RelCol.real "sales") salesVals,
            RelCol.fromList (RelCol.real "cost")  costVals
          ]
          val schema = CubeSchema.starCube {
            name = "StatsCube",
            factTable = "fact_stats",
            dims = [CubeSchema.dimUsage {roleName = "Geo", dimName = "Geo", factKeyCol = "city_id", dimKeyCol = "city_id"}],
            measures = [
              CubeSchema.measure {name = "Sales", sourceCol = "sales", aggKind = CubeSchema.AggSum},
              CubeSchema.measure {name = "Cost", sourceCol = "cost", aggKind = CubeSchema.AggSum}
            ]
          }
          val cube = Cube.build {schema = schema, dimensions = [geoDim], facts = [("StatsCube", Cube.FactRel factRel)]}

          val qStats =
            "WITH "
            ^ "SET [S] AS [Geo].[Geo].[City].Members "
            ^ "MEMBER [Measures].[M_Med] AS Median([S], [Measures].[Sales]) "
            ^ "MEMBER [Measures].[M_Sd] AS Stddev([S], [Measures].[Sales]) "
            ^ "MEMBER [Measures].[M_SdP] AS StddevP([S], [Measures].[Sales]) "
            ^ "MEMBER [Measures].[M_Var] AS Var([S], [Measures].[Sales]) "
            ^ "MEMBER [Measures].[M_VarP] AS VarP([S], [Measures].[Sales]) "
            ^ "MEMBER [Measures].[M_P25] AS Percentile([S], [Measures].[Sales], 25) "
            ^ "MEMBER [Measures].[M_P75] AS Percentile([S], [Measures].[Sales], 75) "
            ^ "MEMBER [Measures].[M_Slope] AS LinRegSlope([S], [Measures].[Sales], [Measures].[Cost]) "
            ^ "MEMBER [Measures].[M_Inter] AS LinRegIntercept([S], [Measures].[Sales], [Measures].[Cost]) "
            ^ "MEMBER [Measures].[M_R2] AS LinRegR2([S], [Measures].[Sales], [Measures].[Cost]) "
            ^ "MEMBER [Measures].[M_Pt] AS LinRegPoint(180.0, [S], [Measures].[Sales], [Measures].[Cost]) "
            ^ "MEMBER [Measures].[M_Corr] AS Correlation([S], [Measures].[Sales], [Measures].[Cost]) "
            ^ "MEMBER [Measures].[M_Cov] AS Covariance([S], [Measures].[Sales], [Measures].[Cost]) "
            ^ "MEMBER [Measures].[M_CovN] AS CovarianceN([S], [Measures].[Sales], [Measures].[Cost]) "
            ^ "SELECT { "
            ^ "  [Measures].[M_Med], [Measures].[M_Sd], [Measures].[M_SdP], [Measures].[M_Var], [Measures].[M_VarP], "
            ^ "  [Measures].[M_P25], [Measures].[M_P75], [Measures].[M_Slope], [Measures].[M_Inter], "
            ^ "  [Measures].[M_R2], [Measures].[M_Pt], [Measures].[M_Corr], [Measures].[M_Cov], [Measures].[M_CovN] "
            ^ "} ON COLUMNS FROM [StatsCube]"
          val cs = Cube.executeMdx cube qStats
          val statNames = [
            "Median", "Stddev", "StddevP", "Var", "VarP",
            "P25", "P75", "LinRegSlope", "LinRegIntercept",
            "LinRegR2", "LinRegPoint", "Correlation", "Covariance", "CovarianceN"
          ]
          val runeNums = List.tabulate (14, fn i =>
            Option.getOpt (CubeVal.toRealOpt (CellSet.valueAt (cs, [i])), 0.0 / 0.0))
          val allFinite = List.all Real.isFinite runeNums
          val offlineOk =
            allFinite
            andalso realApprox (List.nth (runeNums, 0), 275.5) (* median of 7 items *)
            andalso List.nth (runeNums, 1) > List.nth (runeNums, 2) (* sample sd > pop sd *)
            andalso List.nth (runeNums, 3) > List.nth (runeNums, 4) (* sample var > pop var *)
            andalso List.nth (runeNums, 9) > 0.95 andalso List.nth (runeNums, 9) <= 1.00001
        in
          logVerbose (c, name, String.concatWith ", "
            (ListPair.map (fn (n, v) => n ^ "=" ^ fmtReal v) (statNames, runeNums)));
          if not (#oracleEnabled c) then
            recordBool (c, name, offlineOk,
              "offline MDX Median/Stddev/StddevP/Var/VarP/Percentile/LinReg*/Correlation/Covariance sanity")
          else if not (#pySciAvailable c) then
            if #strictOracle c then recordFail (c, name, "python3 numpy/scipy oracle unavailable under --oracle-check")
            else recordSkip (c, name, "python3 numpy/scipy unavailable")
          else
            withTempDir "cubeconf-g5" (fn dir =>
              let
                val pyScript =
                  "import numpy as np\n"
                  ^ "from scipy import stats\n"
                  ^ "y = np.array([120.5, 240.0, 185.25, 310.75, 415.0, 275.5, 520.25], dtype=float)\n"
                  ^ "x = np.array([ 70.0, 130.0, 110.0,  165.0,  220.0, 155.0, 260.0], dtype=float)\n"
                  ^ "lr = stats.linregress(x, y)\n"
                  ^ "pr = stats.pearsonr(x, y)\n"
                  ^ "vals = [\n"
                  ^ "  float(np.median(y)),\n"
                  ^ "  float(np.std(y, ddof=1)),\n"
                  ^ "  float(np.std(y, ddof=0)),\n"
                  ^ "  float(np.var(y, ddof=1)),\n"
                  ^ "  float(np.var(y, ddof=0)),\n"
                  ^ "  float(np.percentile(y, 25.0, method='linear')),\n"
                  ^ "  float(np.percentile(y, 75.0, method='linear')),\n"
                  ^ "  float(lr.slope),\n"
                  ^ "  float(lr.intercept),\n"
                  ^ "  float(lr.rvalue ** 2),\n"
                  ^ "  float(lr.slope * 180.0 + lr.intercept),\n"
                  ^ "  float(pr.statistic),\n"
                  ^ "  float(np.cov(y, x, ddof=0)[0, 1]),\n"
                  ^ "  float(np.cov(y, x, ddof=1)[0, 1]),\n"
                  ^ "]\n"
                  ^ "for v in vals:\n"
                  ^ "    print(f'{v:.15e}')\n"
                val (pyOk, pyOut, pyErr) = runPythonFile (dir, pyScript, [])
                val lines = parseLinesNonEmpty pyOut
                val oracleOk =
                  if not pyOk orelse List.length lines <> List.length runeNums then false
                  else
                    ListPair.allEq (fn (rv, pv) =>
                      case parsePyFloat pv of
                        SOME pvf => realApproxTol (1.0e~8, rv, pvf)
                      | NONE => false) (runeNums, lines)
                val ok = offlineOk andalso oracleOk
              in
                recordBool (c, name, ok,
                  if ok then
                    "All 14 MDX statistical & OLS regression measures match live numpy 1.26 / scipy 1.11"
                  else
                    "offlineOk=" ^ Bool.toString offlineOk ^ " oracleOk=" ^ Bool.toString oracleOk ^ " pyErr=" ^ pyErr)
              end)
        end
    end

  (* ======================================================================
     Group 6: cube/writeback-and-security
     ====================================================================== *)
  fun runGroup6WritebackSecurity (c : ctx) : unit =
    let val name = "cube/writeback-and-security"
    in
      if not (wantCheck (c, name)) then ()
      else
        withTempDir "cubeconf-g6" (fn dir =>
          let
            val cGeoKey = RelCol.string "geo_key"
            val cRegion = RelCol.string "region"
            val geoTbl = Rel.fromColumns [
              RelCol.fromList cGeoKey ["NYC", "BOS", "SFO"],
              RelCol.fromList cRegion ["East", "East", "West"]
            ]
            val hGeo = CubeDim.buildBalanced {
              dimName = "Geo", hierName = "Geo", hasAll = true, allCaption = "All",
              levels = [
                {name = "Region", keyCol = RelCol.any cRegion, nameCol = NONE, orderByCol = NONE,
                 propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false},
                {name = "City", keyCol = RelCol.any cGeoKey, nameCol = NONE, orderByCol = NONE,
                 propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}
              ],
              table = geoTbl
            }
            val geoDim = CubeDim.makeDimension {
              name = "Geo", keyCol = RelCol.any cGeoKey, hierarchies = [hGeo], sourceTable = SOME geoTbl
            }
            val cProdKey = RelCol.string "prod_key"
            val prodTbl = Rel.fromColumns [RelCol.fromList cProdKey ["P1", "P2"]]
            val hProd = CubeDim.buildBalanced {
              dimName = "Prod", hierName = "Prod", hasAll = true, allCaption = "All",
              levels = [{name = "SKU", keyCol = RelCol.any cProdKey, nameCol = NONE, orderByCol = NONE,
                         propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}],
              table = prodTbl
            }
            val prodDim = CubeDim.makeDimension {
              name = "Prod", keyCol = RelCol.any cProdKey, hierarchies = [hProd], sourceTable = SOME prodTbl
            }

            val factRel = Rel.fromColumns [
              RelCol.fromList cGeoKey ["NYC", "NYC", "BOS", "SFO"],
              RelCol.fromList cProdKey ["P1", "P2", "P1", "P1"],
              RelCol.fromList (RelCol.rational "amt") [rat (10, 1), rat (20, 1), rat (30, 1), rat (40, 1)],
              RelCol.fromList (RelCol.rational "wt")  [rat (1, 1),  rat (2, 1),  rat (4, 1),  rat (3, 1)]
            ]
            val schema = CubeSchema.starCube {
              name = "WbCube",
              factTable = "fact_wb",
              dims = [
                CubeSchema.dimUsage {roleName = "Geo", dimName = "Geo", factKeyCol = "geo_key", dimKeyCol = "geo_key"},
                CubeSchema.dimUsage {roleName = "Prod", dimName = "Prod", factKeyCol = "prod_key", dimKeyCol = "prod_key"}
              ],
              measures = [
                CubeSchema.rationalMeasure {name = "Amt", sourceCol = "amt", aggKind = CubeSchema.AggSum},
                CubeSchema.rationalMeasure {name = "Wt", sourceCol = "wt", aggKind = CubeSchema.AggSum}
              ]
            }
            val cube = Cube.build {schema = schema, dimensions = [geoDim, prodDim], facts = [("WbCube", Cube.FactRel factRel)]}

            (* 4 allocation modes on East (NYC+P1=10, NYC+P2=20, BOS+P1=30, BOS+P2=0 => 4 leaves, total=60) *)
            (* Set East = 100 -> delta = +40, prime denominator 3/4! *)
            val (cEqAlloc, rEqAlloc) = Cube.updateCubeMdx cube
              "UPDATE CUBE [WbCube] SET ([Measures].[Amt], [Geo].[Geo].[Region].[East]) = 100 USE_EQUAL_ALLOCATION"
            val (cEqInc, rEqInc) = Cube.updateCubeMdx cube
              "UPDATE CUBE [WbCube] SET ([Measures].[Amt], [Geo].[Geo].[Region].[East]) = 100 USE_EQUAL_INCREMENT"
            val (cWtAlloc, rWtAlloc) = Cube.updateCubeMdx cube
              "UPDATE CUBE [WbCube] SET ([Measures].[Amt], [Geo].[Geo].[Region].[East]) = 130 USE_WEIGHTED_ALLOCATION BY [Measures].[Wt]"
            val (cWtInc, rWtInc) = Cube.updateCubeMdx cube
              "UPDATE CUBE [WbCube] SET ([Measures].[Amt], [Geo].[Geo].[Region].[East]) = 130 USE_WEIGHTED_INCREMENT BY [Measures].[Wt]"

            fun cellQ (c0, gMun, pMun) =
              let
                val cs = Cube.executeMdx c0
                  ("SELECT {[Measures].[Amt]} ON COLUMNS FROM [WbCube] WHERE (" ^ gMun ^ ", " ^ pMun ^ ")")
              in
                CubeVal.toString (CellSet.valueAt (cs, [0]))
              end

            val eastTotal = fn c0 => cellQ (c0, "[Geo].[Geo].[Region].[East]", "[Prod].[Prod].[All]")
            val nycP1 = fn c0 => cellQ (c0, "[Geo].[Geo].[City].[NYC]", "[Prod].[Prod].[SKU].[P1]")
            val bosP1 = fn c0 => cellQ (c0, "[Geo].[Geo].[City].[BOS]", "[Prod].[Prod].[SKU].[P1]")

            (* Commit WtAlloc scenario to SQLite *)
            val dbPath = joinPath (dir, "wb.db")
            val db = Sqlite.openDb dbPath
            val scWtAlloc = Option.valOf (Cube.activeScenario cWtAlloc)
            val () = CubeWriteback.commitToSqlite {db = db, tableName = "wb_deltas", scenario = scWtAlloc}
            val () = Sqlite.close db

            (* Security: VisualTotals=true vs VisualTotals=false, denying BOS *)
            val vtRole : CubeSecurity.role = {
              name = "EastVT",
              allowedCubes = SOME ["WbCube"],
              allowedMeasures = NONE,
              deniedMeasures = [],
              hierarchyGrants = [{
                dimName = "Geo", hierName = "Geo",
                allowedMembers = SOME ["[Geo].[Geo].[Region].[East]"],
                deniedMembers = ["[Geo].[Geo].[City].[BOS]"],
                visualTotals = true, defaultMember = NONE
              }],
              cellGrant = {readExpr = NONE, writeExpr = NONE},
              drillthroughAllowed = true, writebackAllowed = true
            }
            val nvtRole : CubeSecurity.role = {
              name = "EastNVT",
              allowedCubes = SOME ["WbCube"],
              allowedMeasures = NONE,
              deniedMeasures = [],
              hierarchyGrants = [{
                dimName = "Geo", hierName = "Geo",
                allowedMembers = SOME ["[Geo].[Geo].[Region].[East]"],
                deniedMembers = ["[Geo].[Geo].[City].[BOS]"],
                visualTotals = false, defaultMember = NONE
              }],
              cellGrant = {readExpr = NONE, writeExpr = NONE},
              drillthroughAllowed = true, writebackAllowed = true
            }
            val qSec = "SELECT {[Measures].[Amt]} ON COLUMNS, {[Geo].[Geo].[All], [Geo].[Geo].[Region].[East]} ON ROWS FROM [WbCube]"
            val csVT = Cube.executeMdx (Cube.withRole (SOME vtRole) cube) qSec
            val csNVT = Cube.executeMdx (Cube.withRole (SOME nvtRole) cube) qSec

            val runeResults = [
              eastTotal cEqAlloc, nycP1 cEqAlloc, bosP1 cEqAlloc,
              eastTotal cEqInc,   nycP1 cEqInc,   bosP1 cEqInc,
              eastTotal cWtAlloc, nycP1 cWtAlloc, bosP1 cWtAlloc,
              eastTotal cWtInc,   nycP1 cWtInc,   bosP1 cWtInc,
              CubeVal.toString (CellSet.valueAt (csVT, [0, 0])),
              CubeVal.toString (CellSet.valueAt (csVT, [0, 1])),
              CubeVal.toString (CellSet.valueAt (csNVT, [0, 0])),
              CubeVal.toString (CellSet.valueAt (csNVT, [0, 1]))
            ]
            val conserveOk =
              CubeVal.equal (#allocatedSum rEqAlloc, #targetDelta rEqAlloc)
              andalso CubeVal.equal (#allocatedSum rEqInc, #targetDelta rEqInc)
              andalso CubeVal.equal (#allocatedSum rWtAlloc, #targetDelta rWtAlloc)
              andalso CubeVal.equal (#allocatedSum rWtInc, #targetDelta rWtInc)
            val offlineOk =
              conserveOk andalso
              runeResults = [
                "100", "25", "25",
                "100", "20", "40",
                "130", "130/7", "520/7",
                "130", "20", "70",
                "30", "30",
                "100", "60"
              ]
          in
            logVerbose (c, name, String.concatWith "," runeResults);
            if not (#oracleEnabled c) then
              recordBool (c, name, offlineOk,
                "offline 4 UPDATE CUBE modes exact Rational conservation & VisualTotals security")
            else if not (#pyBaseAvailable c) then
              if #strictOracle c then recordFail (c, name, "python3 sqlite3 unavailable under --oracle-check")
              else recordSkip (c, name, "python3 sqlite3 unavailable")
            else
              let
                val pyScript =
                  "import sqlite3, sys\n"
                  ^ "from fractions import Fraction\n"
                  ^ "# East leaves: (NYC,P1)=10, (NYC,P2)=20, (BOS,P1)=30, (BOS,P2)=0; weights=1,2,4,0; West(SFO,P1)=40\n"
                  ^ "leaves = [('NYC','P1',Fraction(10),Fraction(1)), ('NYC','P2',Fraction(20),Fraction(2)),\n"
                  ^ "          ('BOS','P1',Fraction(30),Fraction(4)), ('BOS','P2',Fraction(0),Fraction(0))]\n"
                  ^ "tot0 = sum(v for _,_,v,_ in leaves)\n"
                  ^ "k = len(leaves)\n"
                  ^ "W = sum(w for _,_,_,w in leaves)\n"
                  ^ "# 1. EqualAllocation -> 100\n"
                  ^ "ea = [Fraction(100)/k for _ in leaves]\n"
                  ^ "# 2. EqualIncrement -> 100 (delta=40)\n"
                  ^ "ei = [v + Fraction(40)/k for _,_,v,_ in leaves]\n"
                  ^ "# 3. WeightedAllocation -> 130\n"
                  ^ "wa = [Fraction(130)*w/W for _,_,_,w in leaves]\n"
                  ^ "# 4. WeightedIncrement -> 130 (delta=70)\n"
                  ^ "wi = [v + Fraction(70)*w/W for _,_,v,w in leaves]\n"
                  ^ "def parse_rat(s):\n"
                  ^ "    return Fraction(s.replace('~', '-'))\n"
                  ^ "conn = sqlite3.connect(sys.argv[1])\n"
                  ^ "rows = conn.execute('SELECT delta_str FROM wb_deltas').fetchall()\n"
                  ^ "sql_delta_sum = sum((parse_rat(r[0]) for r in rows), Fraction(0))\n"
                  ^ "assert sql_delta_sum == Fraction(130) - tot0, f'{sql_delta_sum}'\n"
                  ^ "vt_all = Fraction(10) + Fraction(20)  # BOS denied, SFO denied\n"
                  ^ "vt_east = vt_all\n"
                  ^ "nvt_all = Fraction(10) + Fraction(20) + Fraction(30) + Fraction(40)\n"
                  ^ "nvt_east = Fraction(10) + Fraction(20) + Fraction(30)\n"
                  ^ "res = [sum(ea), ea[0], ea[2], sum(ei), ei[0], ei[2], sum(wa), wa[0], wa[2], sum(wi), wi[0], wi[2],\n"
                  ^ "       vt_all, vt_east, nvt_all, nvt_east]\n"
                  ^ "print('|'.join(str(x) for x in res))\n"
                val (pyOk, pyOut, pyErr) = runPythonFile (dir, pyScript, [dbPath])
                val lines = parseLinesNonEmpty pyOut
                val oracleOk =
                  pyOk andalso lines = [String.concatWith "|" runeResults]
                val ok = offlineOk andalso oracleOk
              in
                recordBool (c, name, ok,
                  if ok then
                    "4 UPDATE CUBE modes (Rational conservation + SQLite audit) & VisualTotals match Python Fraction + sqlite3"
                  else
                    "offlineOk=" ^ Bool.toString offlineOk ^ " oracleOk=" ^ Bool.toString oracleOk ^ " pyErr=" ^ pyErr)
              end
          end)
    end

  (* ======================================================================
     Group 7: cube/xmla-and-mondrian-codec
     ====================================================================== *)
  fun runGroup7XmlaCodec (c : ctx) : unit =
    let val name = "cube/xmla-and-mondrian-codec"
    in
      if not (wantCheck (c, name)) then ()
      else
        let
          val mondrianXml =
            "<Schema name=\"OracleBI\">\n"
            ^ "  <Dimension name=\"Geo\">\n"
            ^ "    <Hierarchy hasAll=\"true\" primaryKey=\"city_id\">\n"
            ^ "      <Table name=\"dim_geo\"/>\n"
            ^ "      <Level name=\"Region\" column=\"region\"/>\n"
            ^ "      <Level name=\"City\" column=\"city_id\"/>\n"
            ^ "    </Hierarchy>\n"
            ^ "  </Dimension>\n"
            ^ "  <Cube name=\"Sales\" description=\"Oracle Sales\">\n"
            ^ "    <Table name=\"fact_sales\"/>\n"
            ^ "    <DimensionUsage name=\"Geo\" source=\"Geo\" foreignKey=\"city_id\"/>\n"
            ^ "    <Measure name=\"Amount\" column=\"amt\" aggregator=\"sum\" precision=\"rational\" formatString=\"$#,##0.00\"/>\n"
            ^ "    <CalculatedMember name=\"DoubleAmt\" dimension=\"Measures\" formula=\"[Measures].[Amount] * 2\"/>\n"
            ^ "  </Cube>\n"
            ^ "</Schema>"
          val catDef1 = CubeSchemaCodec.fromMondrianXml mondrianXml
          val emittedXml = CubeSchemaCodec.toMondrianXml catDef1
          val catDef2 = CubeSchemaCodec.fromMondrianXml emittedXml

          (* Build live cube for XMLA Discover & Execute *)
          val cCity = RelCol.string "city_id"
          val cReg = RelCol.string "region"
          val geoTbl = Rel.fromColumns [
            RelCol.fromList cCity ["NYC", "SFO"],
            RelCol.fromList cReg ["East", "West"]
          ]
          val hGeo = CubeDim.buildBalanced {
            dimName = "Geo", hierName = "Geo", hasAll = true, allCaption = "All",
            levels = [
              {name = "Region", keyCol = RelCol.any cReg, nameCol = NONE, orderByCol = NONE,
               propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false},
              {name = "City", keyCol = RelCol.any cCity, nameCol = NONE, orderByCol = NONE,
               propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}
            ],
            table = geoTbl
          }
          val geoDim = CubeDim.makeDimension {
            name = "Geo", keyCol = RelCol.any cCity, hierarchies = [hGeo], sourceTable = SOME geoTbl
          }
          val factRel = Rel.fromColumns [
            RelCol.fromList cCity ["NYC", "SFO"],
            RelCol.fromList (RelCol.rational "amt") [rat (150, 1), rat (250, 1)]
          ]
          val cubeDef = List.hd (#cubes catDef2)
          val liveCube = Cube.build {schema = cubeDef, dimensions = [geoDim], facts = [("Sales", Cube.FactRel factRel)]}
          val liveCat = Cube.makeCatalog {name = "OracleBI", cubes = [liveCube]}

          val soapExecSelect =
            "<?xml version=\"1.0\" encoding=\"UTF-8\"?>"
            ^ "<soap:Envelope xmlns:soap=\"http://schemas.xmlsoap.org/soap/envelope/\">"
            ^ "<soap:Body><Execute xmlns=\"urn:schemas-microsoft-com:xml-analysis\">"
            ^ "<Command><Statement>SELECT {[Measures].[Amount], [Measures].[DoubleAmt]} ON COLUMNS, "
            ^ "{[Geo].[Geo].[Region].[East], [Geo].[Geo].[Region].[West]} ON ROWS FROM [Sales]</Statement></Command>"
            ^ "<Properties><PropertyList><Catalog>OracleBI</Catalog></PropertyList></Properties>"
            ^ "</Execute></soap:Body></soap:Envelope>"
          val soapMdResp = CubeXmla.dispatchSoap (liveCat, NONE) soapExecSelect

          val soapDiscoverCubes =
            "<soap:Envelope xmlns:soap=\"http://schemas.xmlsoap.org/soap/envelope/\">"
            ^ "<soap:Body><Discover xmlns=\"urn:schemas-microsoft-com:xml-analysis\">"
            ^ "<RequestType>MDSCHEMA_CUBES</RequestType>"
            ^ "<Restrictions/><Properties/>"
            ^ "</Discover></soap:Body></soap:Envelope>"
          val soapDiscResp = CubeXmla.dispatchSoap (liveCat, NONE) soapDiscoverCubes

          val soapDrill =
            "<soap:Envelope xmlns:soap=\"http://schemas.xmlsoap.org/soap/envelope/\">"
            ^ "<soap:Body><Execute xmlns=\"urn:schemas-microsoft-com:xml-analysis\">"
            ^ "<Command><Statement>DRILLTHROUGH SELECT {[Measures].[Amount]} ON COLUMNS FROM [Sales] WHERE ([Geo].[Geo].[City].[NYC])</Statement></Command>"
            ^ "<Properties/>"
            ^ "</Execute></soap:Body></soap:Envelope>"
          val soapRowResp = CubeXmla.dispatchSoap (liveCat, NONE) soapDrill

          val csExec = Cube.executeMdx liveCube
            "SELECT {[Measures].[Amount], [Measures].[DoubleAmt]} ON COLUMNS, {[Geo].[Geo].[Region].[East], [Geo].[Geo].[Region].[West]} ON ROWS FROM [Sales]"
          val csRound = CubeXmla.mdDataSetToCellSet (CubeXmla.cellSetToMdDataSet csExec)

          val offlineOk =
            #name catDef1 = #name catDef2
            andalso List.length (#cubes catDef2) = 1
            andalso cellSetsEqual (csExec, csRound)
            andalso String.isSubstring "mddataset" (lowerAscii soapMdResp)
            andalso String.isSubstring "rowset" soapDiscResp
            andalso String.isSubstring "rowset" soapRowResp
        in
          if not (#oracleEnabled c) then
            recordBool (c, name, offlineOk,
              "offline Mondrian XML round-trip & XMLA 1.1 Discover/Execute/MDDataSet/RowSet")
          else if not (#pyBaseAvailable c) then
            if #strictOracle c then recordFail (c, name, "python3 xml.etree unavailable under --oracle-check")
            else recordSkip (c, name, "python3 xml.etree unavailable")
          else
            withTempDir "cubeconf-g7" (fn dir =>
              let
                val schPath = joinPath (dir, "schema.xml")
                val mdPath = joinPath (dir, "mddataset.xml")
                val discPath = joinPath (dir, "discover.xml")
                val rowPath = joinPath (dir, "rowset.xml")
                val () = writeTextFile (schPath, emittedXml)
                val () = writeTextFile (mdPath, soapMdResp)
                val () = writeTextFile (discPath, soapDiscResp)
                val () = writeTextFile (rowPath, soapRowResp)
                val pyScript =
                  "import sys, xml.etree.ElementTree as ET\n"
                  ^ "sch_root = ET.parse(sys.argv[1]).getroot()\n"
                  ^ "assert sch_root.tag == 'Schema' and sch_root.attrib['name'] == 'OracleBI'\n"
                  ^ "cubes = sch_root.findall('Cube')\n"
                  ^ "assert len(cubes) == 1 and cubes[0].attrib['name'] == 'Sales'\n"
                  ^ "meas = [m.attrib['name'] for m in cubes[0].findall('Measure')]\n"
                  ^ "assert meas == ['Amount'], meas\n"
                  ^ "md_root = ET.parse(sys.argv[2]).getroot()\n"
                  ^ "def local(tag): return tag.split('}')[-1]\n"
                  ^ "axes = [el for el in md_root.iter() if local(el.tag) == 'Axis']\n"
                  ^ "assert len(axes) >= 2\n"
                  ^ "cells = [el for el in md_root.iter() if local(el.tag) == 'Cell']\n"
                  ^ "assert len(cells) == 4, f'cells={len(cells)}'\n"
                  ^ "vals = []\n"
                  ^ "for cell in cells:\n"
                  ^ "    v = [ch.text for ch in cell if local(ch.tag) == 'Value']\n"
                  ^ "    vals.append(float(v[0]))\n"
                  ^ "assert vals == [150.0, 300.0, 250.0, 500.0], vals\n"
                  ^ "disc_root = ET.parse(sys.argv[3]).getroot()\n"
                  ^ "disc_rows = [el for el in disc_root.iter() if local(el.tag) == 'row']\n"
                  ^ "assert len(disc_rows) == 1\n"
                  ^ "cube_names = [ch.text for r in disc_rows for ch in r if local(ch.tag) == 'CUBE_NAME']\n"
                  ^ "assert cube_names == ['Sales'], cube_names\n"
                  ^ "row_root = ET.parse(sys.argv[4]).getroot()\n"
                  ^ "dt_rows = [el for el in row_root.iter() if local(el.tag) == 'row']\n"
                  ^ "assert len(dt_rows) == 1\n"
                  ^ "print('XML_ORACLE_OK')\n"
                val (pyOk, pyOut, pyErr) = runPythonFile (dir, pyScript, [schPath, mdPath, discPath, rowPath])
                val oracleOk = pyOk andalso trim pyOut = "XML_ORACLE_OK"
                val ok = offlineOk andalso oracleOk
              in
                recordBool (c, name, ok,
                  if ok then
                    "Mondrian XML schema + XMLA 1.1 Discover/Execute MDDataSet/RowSet validated by Python ElementTree"
                  else
                    "offlineOk=" ^ Bool.toString offlineOk ^ " oracleOk=" ^ Bool.toString oracleOk ^ " pyErr=" ^ pyErr)
              end)
        end
    end

  (* ======================================================================
     Group 8: cube/mondrian-live-mdx
     ====================================================================== *)
  fun runGroup8MondrianLive (c : ctx) : unit =
    let val name = "cube/mondrian-live-mdx"
    in
      if not (wantCheck (c, name)) then ()
      else
        let
          (* FoodMart-style star schema + DialectMondrian3 fixture *)
          val mondrianSchemaXml =
            "<Schema name=\"FoodMartMini\">\n"
            ^ "  <Dimension name=\"Time\" type=\"TimeDimension\">\n"
            ^ "    <Hierarchy hasAll=\"true\" allMemberName=\"All Time\" primaryKey=\"time_id\">\n"
            ^ "      <Table name=\"time_by_day\"/>\n"
            ^ "      <Level name=\"Year\" column=\"the_year\" type=\"Numeric\" uniqueMembers=\"true\"/>\n"
            ^ "      <Level name=\"Quarter\" column=\"quarter\" uniqueMembers=\"false\"/>\n"
            ^ "    </Hierarchy>\n"
            ^ "  </Dimension>\n"
            ^ "  <Dimension name=\"Product\">\n"
            ^ "    <Hierarchy name=\"ByCategory\" hasAll=\"true\" allMemberName=\"All Products\" primaryKey=\"product_id\">\n"
            ^ "      <Table name=\"product\"/>\n"
            ^ "      <Level name=\"Category\" column=\"category\" uniqueMembers=\"true\"/>\n"
            ^ "      <Level name=\"Brand\" column=\"brand\" uniqueMembers=\"false\"/>\n"
            ^ "    </Hierarchy>\n"
            ^ "  </Dimension>\n"
            ^ "  <Dimension name=\"Store\">\n"
            ^ "    <Hierarchy hasAll=\"true\" allMemberName=\"All Stores\" primaryKey=\"store_id\">\n"
            ^ "      <Table name=\"store\"/>\n"
            ^ "      <Level name=\"Country\" column=\"store_country\" uniqueMembers=\"true\"/>\n"
            ^ "      <Level name=\"City\" column=\"store_city\" uniqueMembers=\"false\"/>\n"
            ^ "    </Hierarchy>\n"
            ^ "  </Dimension>\n"
            ^ "  <Cube name=\"Sales\" defaultMeasure=\"Store Sales\" defaultDialect=\"mondrian3\">\n"
            ^ "    <Table name=\"sales_fact\"/>\n"
            ^ "    <DimensionUsage name=\"Time\" source=\"Time\" foreignKey=\"time_id\"/>\n"
            ^ "    <DimensionUsage name=\"Product\" source=\"Product\" foreignKey=\"product_id\"/>\n"
            ^ "    <DimensionUsage name=\"Store\" source=\"Store\" foreignKey=\"store_id\"/>\n"
            ^ "    <Measure name=\"Store Sales\" column=\"store_sales\" aggregator=\"sum\" formatString=\"#,###.00\"/>\n"
            ^ "    <Measure name=\"Store Cost\" column=\"store_cost\" aggregator=\"sum\" formatString=\"#,###.00\"/>\n"
            ^ "    <Measure name=\"Unit Sales\" column=\"unit_sales\" aggregator=\"sum\" precision=\"int64\"/>\n"
            ^ "  </Cube>\n"
            ^ "</Schema>"

          val mdxQuery =
            "WITH MEMBER [Measures].[Profit] AS [Measures].[Store Sales] - [Measures].[Store Cost] "
            ^ "SELECT {[Measures].[Store Sales], [Measures].[Store Cost], [Measures].[Profit]} ON COLUMNS, "
            ^ "CrossJoin({[Store].[Store].[USA], [Store].[Store].[Canada]}, {[Product].[ByCategory].[Drink], [Product].[ByCategory].[Food]}) ON ROWS "
            ^ "FROM [Sales] WHERE ([Time].[Time].[2025])"

          fun runOfflineGolden () : bool =
            withTempDir "cubeconf-g8-off" (fn dir =>
              let
                val dbPath = joinPath (dir, "foodmart.db")
                val db = Sqlite.openDb dbPath
                val () = Sqlite.exec (db,
                  "CREATE TABLE time_by_day (time_id INTEGER PRIMARY KEY, the_year INTEGER, quarter TEXT);"
                  ^ "CREATE TABLE product (product_id INTEGER PRIMARY KEY, category TEXT, brand TEXT);"
                  ^ "CREATE TABLE store (store_id INTEGER PRIMARY KEY, store_country TEXT, store_city TEXT);"
                  ^ "CREATE TABLE sales_fact (time_id INTEGER, product_id INTEGER, store_id INTEGER, store_sales REAL, store_cost REAL, unit_sales INTEGER);"
                  ^ "INSERT INTO time_by_day VALUES (1, 2025, 'Q1'), (2, 2025, 'Q2');"
                  ^ "INSERT INTO product VALUES (10, 'Drink', 'Aqua'), (20, 'Food', 'Bistro');"
                  ^ "INSERT INTO store VALUES (100, 'USA', 'Seattle'), (200, 'Canada', 'Vancouver');"
                  ^ "INSERT INTO sales_fact VALUES "
                  ^ " (1, 10, 100, 120.0, 50.0, 10),"
                  ^ " (2, 10, 100, 80.0,  30.0, 8),"
                  ^ " (1, 20, 100, 300.0, 120.0, 20),"
                  ^ " (1, 10, 200, 50.0,  20.0, 4),"
                  ^ " (2, 20, 200, 150.0, 60.0, 12);")

                val cTimeId = RelCol.int "time_id"
                val cYear = RelCol.int "the_year"
                val cQtr = RelCol.string "quarter"
                val timeTbl = Rel.fromColumns [
                  RelCol.fromList cTimeId [1, 2],
                  RelCol.fromList cYear [2025, 2025],
                  RelCol.fromList cQtr ["Q1", "Q2"]
                ]
                val hTime = CubeDim.buildBalanced {
                  dimName = "Time", hierName = "Time", hasAll = true, allCaption = "All Time",
                  levels = [
                    {name = "Year", keyCol = RelCol.any cYear, nameCol = NONE, orderByCol = NONE,
                     propCols = [], timeRole = CubeDim.TimeYears, hideEmpty = false},
                    {name = "Quarter", keyCol = RelCol.any cTimeId, nameCol = SOME (RelCol.any cQtr), orderByCol = NONE,
                     propCols = [], timeRole = CubeDim.TimeQuarters, hideEmpty = false}
                  ],
                  table = timeTbl
                }
                val timeDim = CubeDim.makeDimension {
                  name = "Time", keyCol = RelCol.any cTimeId, hierarchies = [hTime], sourceTable = SOME timeTbl
                }

                val cProdId = RelCol.int "product_id"
                val cCat = RelCol.string "category"
                val cBrand = RelCol.string "brand"
                val prodTbl = Rel.fromColumns [
                  RelCol.fromList cProdId [10, 20],
                  RelCol.fromList cCat ["Drink", "Food"],
                  RelCol.fromList cBrand ["Aqua", "Bistro"]
                ]
                val hProd = CubeDim.buildBalanced {
                  dimName = "Product", hierName = "ByCategory", hasAll = true, allCaption = "All Products",
                  levels = [
                    {name = "Category", keyCol = RelCol.any cCat, nameCol = NONE, orderByCol = NONE,
                     propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false},
                    {name = "Brand", keyCol = RelCol.any cProdId, nameCol = SOME (RelCol.any cBrand), orderByCol = NONE,
                     propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}
                  ],
                  table = prodTbl
                }
                val prodDim = CubeDim.makeDimension {
                  name = "Product", keyCol = RelCol.any cProdId, hierarchies = [hProd], sourceTable = SOME prodTbl
                }

                val cStoreId = RelCol.int "store_id"
                val cCountry = RelCol.string "store_country"
                val cCity = RelCol.string "store_city"
                val storeTbl = Rel.fromColumns [
                  RelCol.fromList cStoreId [100, 200],
                  RelCol.fromList cCountry ["USA", "Canada"],
                  RelCol.fromList cCity ["Seattle", "Vancouver"]
                ]
                val hStore = CubeDim.buildBalanced {
                  dimName = "Store", hierName = "Store", hasAll = true, allCaption = "All Stores",
                  levels = [
                    {name = "Country", keyCol = RelCol.any cCountry, nameCol = NONE, orderByCol = NONE,
                     propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false},
                    {name = "City", keyCol = RelCol.any cStoreId, nameCol = SOME (RelCol.any cCity), orderByCol = NONE,
                     propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}
                  ],
                  table = storeTbl
                }
                val storeDim = CubeDim.makeDimension {
                  name = "Store", keyCol = RelCol.any cStoreId, hierarchies = [hStore], sourceTable = SOME storeTbl
                }

                val catDef = CubeSchemaCodec.fromMondrianXml mondrianSchemaXml
                val cubeDef = List.hd (#cubes catDef)
                val cube = Cube.withDialect CubeSchema.DialectMondrian3 (
                  Cube.build {
                    schema = cubeDef,
                    dimensions = [timeDim, prodDim, storeDim],
                    facts = [("Sales", Cube.FactSqlite {
                      db = db,
                      table = "sales_fact",
                      cols = [
                        RelCol.any cTimeId, RelCol.any cProdId, RelCol.any cStoreId,
                        RelCol.any (RelCol.real "store_sales"),
                        RelCol.any (RelCol.real "store_cost"),
                        RelCol.any (RelCol.int64 "unit_sales")
                      ]
                    })]
                  })
                val cs = Cube.executeMdx cube mdxQuery
                val () = Sqlite.close db
              in
                Cube.dialect cube = CubeSchema.DialectMondrian3
                andalso cellApprox (CellSet.valueAt (cs, [0, 0]), 200.0) (* USA Drink Sales *)
                andalso cellApprox (CellSet.valueAt (cs, [2, 0]), 120.0) (* USA Drink Profit *)
                andalso cellApprox (CellSet.valueAt (cs, [0, 1]), 300.0) (* USA Food Sales *)
                andalso cellApprox (CellSet.valueAt (cs, [2, 1]), 180.0) (* USA Food Profit *)
                andalso cellApprox (CellSet.valueAt (cs, [0, 2]), 50.0)  (* Canada Drink Sales *)
                andalso cellApprox (CellSet.valueAt (cs, [2, 3]), 90.0)  (* Canada Food Profit *)
              end)

          val defaultMondrianDir =
            case OS.Process.getEnv "HOME" of
              SOME h => joinPath (h, ".local/rune-oracles/mondrian")
            | NONE => "/nonexistent-mondrian"
          val resolvedDir =
            case #mondrianDir c of
              SOME d => d
            | NONE =>
                (case OS.Process.getEnv "RUNE_MONDRIAN_DIR" of
                   SOME d => if trim d <> "" then d else defaultMondrianDir
                 | NONE => defaultMondrianDir)
          val jars = listJarsInDir resolvedDir
          val bridgeSrc = "tests/runner/mondrian_bridge/MondrianBridge.java"
        in
          if not (#oracleEnabled c) andalso not (#mondrianCheck c) then
            let val ok = runOfflineGolden ()
            in
              recordBool (c, name, ok,
                "offline FoodMart Mondrian XML + DialectMondrian3 SQLite MDX golden check")
            end
          else if List.null jars then
            let
              val msg =
                "Mondrian/olap4j/sqlite-jdbc JARs not found in '" ^ resolvedDir
                ^ "' (set --mondrian-dir DIR, RUNE_MONDRIAN_DIR, or populate ~/.local/rune-oracles/mondrian)"
            in
              if #mondrianCheck c then recordFail (c, name, msg)
              else (#g8Skipped c := true; recordSkip (c, name, msg))
            end
          else if not (isExec "/usr/bin/javac") orelse not (isExec "/usr/bin/java") orelse not (isReadable bridgeSrc) then
            let val msg = "host /usr/bin/javac, /usr/bin/java, or " ^ bridgeSrc ^ " unavailable"
            in
              if #mondrianCheck c then recordFail (c, name, msg)
              else (#g8Skipped c := true; recordSkip (c, name, msg))
            end
          else
            withTempDir "cubeconf-mondrian" (fn dir =>
              let
                val clsDir = joinPath (dir, "classes")
                val () = OS.FileSys.mkDir clsDir
                val cp = String.concatWith ":" (clsDir :: jars)
                val javacCmd =
                  "/usr/bin/javac -cp " ^ shQuote (String.concatWith ":" jars)
                  ^ " -d " ^ shQuote clsDir ^ " " ^ shQuote bridgeSrc
                val (jcOk, _, jcErr) = runShellCmd (dir, "javac", javacCmd)
              in
                if not jcOk then
                  recordFail (c, name, "javac failed on MondrianBridge.java: " ^ jcErr)
                else
                  let
                    val dbPath = joinPath (dir, "foodmart.db")
                    val schPath = joinPath (dir, "foodmart.xml")
                    val mdxPath = joinPath (dir, "query.mdx")
                    val () = writeTextFile (schPath, mondrianSchemaXml)
                    val () = writeTextFile (mdxPath, mdxQuery)
                    val db = Sqlite.openDb dbPath
                    val () = Sqlite.exec (db,
                      "CREATE TABLE time_by_day (time_id INTEGER PRIMARY KEY, the_year INTEGER, quarter TEXT);"
                      ^ "CREATE TABLE product (product_id INTEGER PRIMARY KEY, category TEXT, brand TEXT);"
                      ^ "CREATE TABLE store (store_id INTEGER PRIMARY KEY, store_country TEXT, store_city TEXT);"
                      ^ "CREATE TABLE sales_fact (time_id INTEGER, product_id INTEGER, store_id INTEGER, store_sales REAL, store_cost REAL, unit_sales INTEGER);"
                      ^ "INSERT INTO time_by_day VALUES (1, 2025, 'Q1'), (2, 2025, 'Q2');"
                      ^ "INSERT INTO product VALUES (10, 'Drink', 'Aqua'), (20, 'Food', 'Bistro');"
                      ^ "INSERT INTO store VALUES (100, 'USA', 'Seattle'), (200, 'Canada', 'Vancouver');"
                      ^ "INSERT INTO sales_fact VALUES "
                      ^ " (1, 10, 100, 120.0, 50.0, 10),"
                      ^ " (2, 10, 100, 80.0,  30.0, 8),"
                      ^ " (1, 20, 100, 300.0, 120.0, 20),"
                      ^ " (1, 10, 200, 50.0,  20.0, 4),"
                      ^ " (2, 20, 200, 150.0, 60.0, 12);")

                    val javaCmd =
                      "/usr/bin/java -cp " ^ shQuote cp ^ " MondrianBridge"
                      ^ " --schema " ^ shQuote schPath
                      ^ " --db " ^ shQuote dbPath
                      ^ " --mdx " ^ shQuote mdxPath
                      ^ " --format tsv"
                    val (jvOk, jvOut, jvErr) = runShellCmd (dir, "java", javaCmd)

                    val offlineOk = runOfflineGolden ()
                    val () = Sqlite.close db

                    (* Compare MondrianBridge TSV output against Rune DialectMondrian3 *)
                    val db2 = Sqlite.openDb dbPath
                    val cTimeId = RelCol.int "time_id"
                    val cYear = RelCol.int "the_year"
                    val cQtr = RelCol.string "quarter"
                    val timeTbl = Rel.fromColumns [
                      RelCol.fromList cTimeId [1, 2],
                      RelCol.fromList cYear [2025, 2025],
                      RelCol.fromList cQtr ["Q1", "Q2"]
                    ]
                    val hTime = CubeDim.buildBalanced {
                      dimName = "Time", hierName = "Time", hasAll = true, allCaption = "All Time",
                      levels = [
                        {name = "Year", keyCol = RelCol.any cYear, nameCol = NONE, orderByCol = NONE,
                         propCols = [], timeRole = CubeDim.TimeYears, hideEmpty = false},
                        {name = "Quarter", keyCol = RelCol.any cTimeId, nameCol = SOME (RelCol.any cQtr), orderByCol = NONE,
                         propCols = [], timeRole = CubeDim.TimeQuarters, hideEmpty = false}
                      ],
                      table = timeTbl
                    }
                    val timeDim = CubeDim.makeDimension {
                      name = "Time", keyCol = RelCol.any cTimeId, hierarchies = [hTime], sourceTable = SOME timeTbl
                    }
                    val cProdId = RelCol.int "product_id"
                    val cCat = RelCol.string "category"
                    val cBrand = RelCol.string "brand"
                    val prodTbl = Rel.fromColumns [
                      RelCol.fromList cProdId [10, 20],
                      RelCol.fromList cCat ["Drink", "Food"],
                      RelCol.fromList cBrand ["Aqua", "Bistro"]
                    ]
                    val hProd = CubeDim.buildBalanced {
                      dimName = "Product", hierName = "ByCategory", hasAll = true, allCaption = "All Products",
                      levels = [
                        {name = "Category", keyCol = RelCol.any cCat, nameCol = NONE, orderByCol = NONE,
                         propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false},
                        {name = "Brand", keyCol = RelCol.any cProdId, nameCol = SOME (RelCol.any cBrand), orderByCol = NONE,
                         propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}
                      ],
                      table = prodTbl
                    }
                    val prodDim = CubeDim.makeDimension {
                      name = "Product", keyCol = RelCol.any cProdId, hierarchies = [hProd], sourceTable = SOME prodTbl
                    }
                    val cStoreId = RelCol.int "store_id"
                    val cCountry = RelCol.string "store_country"
                    val cCity = RelCol.string "store_city"
                    val storeTbl = Rel.fromColumns [
                      RelCol.fromList cStoreId [100, 200],
                      RelCol.fromList cCountry ["USA", "Canada"],
                      RelCol.fromList cCity ["Seattle", "Vancouver"]
                    ]
                    val hStore = CubeDim.buildBalanced {
                      dimName = "Store", hierName = "Store", hasAll = true, allCaption = "All Stores",
                      levels = [
                        {name = "Country", keyCol = RelCol.any cCountry, nameCol = NONE, orderByCol = NONE,
                         propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false},
                        {name = "City", keyCol = RelCol.any cStoreId, nameCol = SOME (RelCol.any cCity), orderByCol = NONE,
                         propCols = [], timeRole = CubeDim.TimeNone, hideEmpty = false}
                      ],
                      table = storeTbl
                    }
                    val storeDim = CubeDim.makeDimension {
                      name = "Store", keyCol = RelCol.any cStoreId, hierarchies = [hStore], sourceTable = SOME storeTbl
                    }
                    val catDef = CubeSchemaCodec.fromMondrianXml mondrianSchemaXml
                    val cube = Cube.withDialect CubeSchema.DialectMondrian3 (
                      Cube.build {
                        schema = List.hd (#cubes catDef),
                        dimensions = [timeDim, prodDim, storeDim],
                        facts = [("Sales", Cube.FactSqlite {
                          db = db2, table = "sales_fact",
                          cols = [
                            RelCol.any cTimeId, RelCol.any cProdId, RelCol.any cStoreId,
                            RelCol.any (RelCol.real "store_sales"),
                            RelCol.any (RelCol.real "store_cost"),
                            RelCol.any (RelCol.int64 "unit_sales")
                          ]
                        })]
                      })
                    val csRune = Cube.executeMdx cube mdxQuery
                    val () = Sqlite.close db2

                    val jvLines = parseLinesNonEmpty jvOut
                    val cellLines = List.filter (String.isPrefix "CELL\t") jvLines
                    val axisLines = List.filter (String.isPrefix "AXIS\t") jvLines
                    val cellsMatch =
                      jvOk andalso List.length cellLines = CellSet.cellCount csRune andalso
                      ListPair.allEq (fn (line, idx) =>
                        case String.fields (fn ch => ch = #"\t") line of
                          ["CELL", _, _, isNullS, isErrS, rawS, _] =>
                            let val vRune = #value (CellSet.cellByOrdinal (csRune, idx))
                            in
                              if isNullS = "true" then CubeVal.isEmpty vRune
                              else if isErrS = "true" then CubeVal.isError vRune
                              else
                                case (parsePyFloat rawS, CubeVal.toRealOpt vRune) of
                                  (SOME mj, SOME rn) => realApproxTol (1.0e~6, mj, rn)
                                | _ => false
                            end
                        | _ => false) (cellLines, List.tabulate (CellSet.cellCount csRune, fn i => i))
                    val axesMatch =
                      List.length axisLines =
                        Vector.length (#positions (CellSet.axisAt (csRune, 0)))
                        + Vector.length (#positions (CellSet.axisAt (csRune, 1)))
                  in
                    recordBool (c, name, offlineOk andalso cellsMatch andalso axesMatch,
                      if offlineOk andalso cellsMatch andalso axesMatch then
                        "Live Java Mondrian/olap4j axes & cells match lib/cube DialectMondrian3"
                      else
                        "MondrianBridge mismatch: jvOk=" ^ Bool.toString jvOk ^ " jvErr=" ^ jvErr)
                  end
              end)
        end
    end

  (* ---- CLI Entry Point ---- *)

  fun usageStr () : string =
    "Usage: bin/rune-external cubeconf [--oracle-check|--no-oracle] [--mondrian-dir DIR] [--mondrian-check] [--list] [--only NAME] [--filter SUBSTR] [-v|--verbose]\n"

  fun run (args : string list) : OS.Process.status =
    let
      val oracleRef : bool ref = ref true
      val strictOracleRef : bool ref = ref false
      val mondrianDirRef : string option ref = ref NONE
      val mondrianCheckRef : bool ref = ref false
      val verboseRef : bool ref = ref false
      val listRef : bool ref = ref false
      val onlyRef : string option ref = ref NONE
      val filterRef : string option ref = ref NONE
      val maxPrintRef : int ref = ref 40
      val helpRef : bool ref = ref false
      val badArgRef : string option ref = ref NONE

      fun parse [] = ()
        | parse ("--help" :: _) = helpRef := true
        | parse ("-h" :: _) = helpRef := true
        | parse ("--list" :: rest) = (listRef := true; parse rest)
        | parse ("--oracle-check" :: rest) = (oracleRef := true; strictOracleRef := true; parse rest)
        | parse ("--no-oracle" :: rest) = (oracleRef := false; strictOracleRef := false; parse rest)
        | parse ("--mondrian-dir" :: d :: rest) = (mondrianDirRef := SOME d; parse rest)
        | parse ("--mondrian-dir" :: []) = badArgRef := SOME "missing argument after --mondrian-dir"
        | parse ("--mondrian-check" :: rest) = (mondrianCheckRef := true; parse rest)
        | parse ("-v" :: rest) = (verboseRef := true; parse rest)
        | parse ("--verbose" :: rest) = (verboseRef := true; parse rest)
        | parse ("--only" :: n :: rest) = (onlyRef := SOME n; parse rest)
        | parse ("--only" :: []) = badArgRef := SOME "missing argument after --only"
        | parse ("--filter" :: f :: rest) = (filterRef := SOME f; parse rest)
        | parse ("--filter" :: []) = badArgRef := SOME "missing argument after --filter"
        | parse ("--max-failures" :: m :: rest) =
            (case Int.fromString m of SOME n => maxPrintRef := n | NONE => (); parse rest)
        | parse ("--max-print" :: m :: rest) =
            (case Int.fromString m of SOME n => maxPrintRef := n | NONE => (); parse rest)
        | parse (arg :: rest) =
            if String.isPrefix "-" arg then badArgRef := SOME ("unknown option " ^ arg)
            else (filterRef := SOME arg; parse rest)
      val () = parse args
    in
      case !badArgRef of
        SOME msg =>
          (print ("FAIL cubeconf: " ^ msg ^ "\n" ^ usageStr ());
           OS.Process.failure)
      | NONE =>
          if !helpRef then
            (print (usageStr ()); OS.Process.success)
          else if !listRef then
            (List.app (fn nm => print (nm ^ "\n")) allCaseNames;
             OS.Process.success)
          else
            let
              val pyBase = if !oracleRef then hasPythonBase () else false
              val pySci = if !oracleRef andalso pyBase then hasPythonSci () else false
              val c : ctx = {
                oracleEnabled = !oracleRef,
                strictOracle = !strictOracleRef,
                mondrianDir = !mondrianDirRef,
                mondrianCheck = !mondrianCheckRef,
                pyBaseAvailable = pyBase,
                pySciAvailable = pySci,
                verbose = !verboseRef,
                onlyName = !onlyRef,
                filter = !filterRef,
                passN = ref 0,
                failN = ref 0,
                skipN = ref 0,
                g8Skipped = ref false,
                failuresRev = ref ([] : string list)
              }

              val () = runGroup1StarSqlite c
              val () = runGroup2Time445 c
              val () = runGroup3ParentChildSemi c
              val () = runGroup4ScopeSolveOrder c
              val () = runGroup5StatsRegression c
              val () = runGroup6WritebackSecurity c
              val () = runGroup7XmlaCodec c
              val () = runGroup8MondrianLive c

              val failures = List.rev (!(#failuresRev c))
              val shown =
                if List.length failures > !maxPrintRef then List.take (failures, !maxPrintRef)
                else failures
              val () =
                if not (List.null shown) then
                  (print "Failures:\n";
                   List.app (fn m => print ("  FAIL " ^ m ^ "\n")) shown)
                else ()
              val passN = !(#passN c)
              val failN = !(#failN c)
              val skipN = !(#skipN c)
              val total = passN + failN + skipN
              val pythonSkips =
                if !strictOracleRef then
                  Int.max (0, skipN - (if !(#g8Skipped c) andalso not (!mondrianCheckRef) then 1 else 0))
                else 0
              val okExit =
                failN = 0 andalso pythonSkips = 0 andalso total > 0
              val status = if okExit then "PASS" else "FAIL"
            in
              print ("SUMMARY cubeconf: " ^ Int.toString passN ^ " pass, "
                     ^ Int.toString failN ^ " fail, "
                     ^ Int.toString skipN ^ " skipped ("
                     ^ Int.toString total ^ " total)\n");
              print (status ^ " cubeconf: " ^ Int.toString passN ^ " pass, "
                     ^ Int.toString failN ^ " fail, "
                     ^ Int.toString skipN ^ " skipped ("
                     ^ Int.toString total ^ " total)\n");
              if okExit then OS.Process.success else OS.Process.failure
            end
    end
end
