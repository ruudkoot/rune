(* Standalone Rune-only example: TPC-H-style OLAP & SQLite Pushdown.
   Demonstrates RelIo (fromCsvInfer + JSON export), RelSqlite (toTable, scanTable,
   SQL pushdown for WHERE/INNER JOIN/GROUP BY/LIMIT, hybrid SQL+UDF predicate
   splitting, lastSql, lastTelemetry), Rel.rollup / Rel.cube with Agg.grouping
   bitmasks and Agg.filter, and RelFmt.toString table display.
   Supports optional --out DIR (or --out=DIR) and -h/--help. *)
structure TpchOlapAndSqlitePushdownExample =
struct
  infix 1 |>
  fun x |> f = f x

  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("tpch_olap_and_sqlite_pushdown failed: " ^ msg)

  fun approx (a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= 1.0e~6 * Real.max (1.0, Real.max (Real.abs a, Real.abs b))

  fun vecToList v = Vector.foldr (op ::) [] v

  fun cleanupFiles (dbPath : string) : unit =
    List.app (fn suf =>
      let val p = dbPath ^ suf
      in OS.FileSys.remove p handle OS.SysErr _ => ()
      end) ["", "-journal", "-wal", "-shm", "-subjournal"]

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

  fun configWithLattice (lat : bool) : RelPlan.opt_config = {
    pruneProjections = #pruneProjections RelPlan.defaultConfig,
    pushPredicates = #pushPredicates RelPlan.defaultConfig,
    fuseFilters = #fuseFilters RelPlan.defaultConfig,
    pushToBackends = #pushToBackends RelPlan.defaultConfig,
    latticeRollup = lat,
    autoCyclicWcoj = #autoCyclicWcoj RelPlan.defaultConfig
  }

  fun relToSortedRowStrings (r : Rel.t) : string list =
    let
      val m = Rel.materialize r
      val nr = Rel.nrows m
      val cols = Rel.columns m
      val rows =
        List.tabulate (nr, fn i =>
          String.concatWith "|" (List.map (fn d => RelCol.showAt (d, i)) cols))
      fun insertSorted (x, []) = [x]
        | insertSorted (x, y :: ys) =
            if String.compare (x, y) <> GREATER then x :: y :: ys
            else y :: insertSorted (x, ys)
    in
      List.foldl insertSorted [] rows
    end

  fun runExample (outOpt : string option) : unit =
    withOutputDir (outOpt, fn dir =>
      let
        (* 1. CSV Ingestion via RelIo.fromCsvInfer *)
        val nationCsv =
          "nationkey,nation,region\n" ^
          "10,UNITED STATES,AMERICA\n" ^
          "20,GERMANY,EUROPE\n" ^
          "30,JAPAN,ASIA\n"

        val ordersCsv =
          "orderkey,nationkey,segment,priority\n" ^
          "1001,10,AUTOMOBILE,true\n" ^
          "1002,10,MACHINERY,false\n" ^
          "1003,20,AUTOMOBILE,true\n" ^
          "1004,20,BUILDING,false\n" ^
          "1005,30,MACHINERY,true\n" ^
          "1006,30,AUTOMOBILE,false\n"

        val lineitemCsv =
          "orderkey,shipmode,extprice,discount,shipdate,returnflag\n" ^
          "1001,AIR,1200.0,0.05,2026-03-10,false\n" ^
          "1001,TRUCK,800.0,0.10,2026-03-12,false\n" ^
          "1002,AIR,450.0,0.00,2026-03-15,true\n" ^
          "1002,RAIL,900.0,0.05,2026-03-18,false\n" ^
          "1003,AIR,2000.0,0.10,2026-04-02,false\n" ^
          "1003,SHIP,1500.0,0.05,2026-04-05,false\n" ^
          "1004,TRUCK,600.0,0.00,2026-04-08,true\n" ^
          "1005,AIR,1800.0,0.05,2026-05-01,false\n" ^
          "1005,RAIL,700.0,0.10,2026-05-04,false\n" ^
          "1006,AIR,950.0,0.00,2026-05-09,false\n"

        val nationRel = RelIo.fromCsvInfer {options = Csv.defaultOptions, sampleRows = 10} nationCsv
        val ordersRel = RelIo.fromCsvInfer {options = Csv.defaultOptions, sampleRows = 10} ordersCsv
        val lineitemRel = RelIo.fromCsvInfer {options = Csv.defaultOptions, sampleRows = 20} lineitemCsv

        val () = need (Rel.nrows nationRel = 3 andalso Rel.nrows ordersRel = 6 andalso Rel.nrows lineitemRel = 10,
                       "unexpected CSV row counts")
        val () = need (Rel.schema lineitemRel =
                         [("orderkey", RelCol.KInt),
                          ("shipmode", RelCol.KString),
                          ("extprice", RelCol.KReal),
                          ("discount", RelCol.KReal),
                          ("shipdate", RelCol.KDate),
                          ("returnflag", RelCol.KBool)],
                       "fromCsvInfer schema mismatch for lineitem")

        (* Column witnesses *)
        val cNationKey = RelCol.int "nationkey"
        val cNation = RelCol.string "nation"
        val cRegion = RelCol.string "region"
        val cOrderKey = RelCol.int "orderkey"
        val cSegment = RelCol.string "segment"
        val cPriority = RelCol.bool "priority"
        val cShipMode = RelCol.string "shipmode"
        val cExtPrice = RelCol.real "extprice"
        val cDiscount = RelCol.real "discount"
        val cShipDate = RelCol.date "shipdate"
        val cReturnFlag = RelCol.bool "returnflag"

        (* Derived net charge = extprice * (1.0 - discount) *)
        val cCharge = RelCol.real "charge"
        val lineitemEnriched =
          lineitemRel
          |> Rel.extend (cCharge,
               RelExpr.mul (RelExpr.col cExtPrice,
                            RelExpr.sub (RelExpr.litReal 1.0, RelExpr.col cDiscount)))

        (* 2. Export to SQLite via RelSqlite.toTable & Push Down Queries via scanTable *)
        val dbPath = OS.Path.concat (dir, "tpch_olap.db")
        val () = cleanupFiles dbPath

        val (pushdownSql, pushdownTel, pushdownTableStr, hybridSql, hybridTel, hybridRows) =
          Sqlite.withDb dbPath (fn db =>
            let
              val () = RelSqlite.toTable (db, "nation", nationRel)
              val () = RelSqlite.toTable (db, "orders", ordersRel)
              val () = RelSqlite.toTable (db, "lineitem", lineitemEnriched)

              val nationCols = [RelCol.any cNationKey, RelCol.any cNation, RelCol.any cRegion]
              val ordersCols = [RelCol.any cOrderKey, RelCol.any cNationKey, RelCol.any cSegment, RelCol.any cPriority]
              val lineCols = [RelCol.any cOrderKey, RelCol.any cShipMode, RelCol.any cExtPrice,
                              RelCol.any cDiscount, RelCol.any cShipDate, RelCol.any cReturnFlag,
                              RelCol.any cCharge]

              val nationDb = RelSqlite.scanTable (db, "nation", nationCols)
              val ordersDb = RelSqlite.scanTable (db, "orders", ordersCols)
              val lineDb = RelSqlite.scanTable (db, "lineitem", lineCols)

              val cSumCharge = RelCol.real "sum_charge"
              val cOrderCnt = RelCol.int "line_cnt"
              val cPriCharge = RelCol.real "priority_charge"

              val aggs = [
                RelExpr.Agg.sum (cSumCharge, cCharge),
                RelExpr.Agg.filter (RelExpr.eq (RelExpr.col cPriority, RelExpr.litBool true),
                                    RelExpr.Agg.sum (cPriCharge, cCharge)),
                RelExpr.Agg.count cOrderCnt
              ]

              (* Full SQL pushdown: INNER JOIN + WHERE + GROUP BY + LIMIT *)
              fun buildOlapQuery (nR, oR, lR) =
                Rel.equijoin [RelCol.any cOrderKey] (oR, lR)
                |> (fn j => Rel.equijoin [RelCol.any cNationKey] (j, nR))
                |> Rel.select (RelExpr.andb
                     (RelExpr.eq (RelExpr.col cReturnFlag, RelExpr.litBool false),
                      RelExpr.ge (RelExpr.col cExtPrice, RelExpr.litReal 700.0)))
                |> Rel.groupBy [RelCol.any cRegion, RelCol.any cShipMode] aggs
                |> Rel.limit 4

              val qDb = buildOlapQuery (nationDb, ordersDb, lineDb) |> Rel.materialize
              val qMem =
                buildOlapQuery (nationRel, ordersRel, lineitemEnriched)
                |> Rel.materialize

              val sql = RelSqlite.lastSql qDb
              val tel = Rel.lastTelemetry qDb
              val () = need (#pushedJoin tel, "expected pushedJoin = true")
              val () = need (#pushedFilter tel, "expected pushedFilter = true")
              val () = need (#pushedGroupBy tel, "expected pushedGroupBy = true")
              val () = need (#pushedLimit tel = SOME 4, "expected pushedLimit = SOME 4")
              val () = need (String.isSubstring "INNER JOIN" sql
                             andalso String.isSubstring "WHERE" sql
                             andalso String.isSubstring "GROUP BY" sql
                             andalso String.isSubstring "LIMIT 4" sql,
                             "generated SQL missing expected clauses: " ^ sql)
              val () = need (Rel.nrows qDb <= 4 andalso Rel.nrows qDb = #rowsFetched tel,
                             "rowsFetched mismatch with nrows")

              (* Verify aggregation parity against in-memory Rel without LIMIT *)
              fun buildFullAgg (nR, oR, lR) =
                Rel.equijoin [RelCol.any cOrderKey] (oR, lR)
                |> (fn j => Rel.equijoin [RelCol.any cNationKey] (j, nR))
                |> Rel.select (RelExpr.andb
                     (RelExpr.eq (RelExpr.col cReturnFlag, RelExpr.litBool false),
                      RelExpr.ge (RelExpr.col cExtPrice, RelExpr.litReal 700.0)))
                |> Rel.groupBy [RelCol.any cRegion, RelCol.any cShipMode] aggs
                |> Rel.materialize

              val fullDb = buildFullAgg (nationDb, ordersDb, lineDb)
              val fullMem = buildFullAgg (nationRel, ordersRel, lineitemEnriched)
              val () = need (relToSortedRowStrings fullDb = relToSortedRowStrings fullMem,
                             "SQLite pushdown query differs from in-memory Rel")

              (* Hybrid SQL + UDF predicate splitting:
                 SQL pushes `shipmode = 'AIR'` (5 rows out of 10),
                 UDF residual filters `(Real.round extprice) mod 100 = 0` -> 1200, 2000, 1800 (3 rows) *)
              val udfCalls = ref 0
              val hybridPred =
                RelExpr.andb
                  (RelExpr.eq (RelExpr.col cShipMode, RelExpr.litStr "AIR"),
                   RelExpr.map (fn p => (udfCalls := !udfCalls + 1; Real.round p mod 100 = 0))
                               (RelExpr.col cExtPrice))
              val qHybridDb =
                lineDb
                |> Rel.select hybridPred
                |> Rel.projectDroppingKeys [RelCol.any cOrderKey, RelCol.any cExtPrice]
                |> Rel.materialize
              val qHybridMem =
                lineitemEnriched
                |> Rel.select (RelExpr.andb
                     (RelExpr.eq (RelExpr.col cShipMode, RelExpr.litStr "AIR"),
                      RelExpr.map (fn p => Real.round p mod 100 = 0) (RelExpr.col cExtPrice)))
                |> Rel.projectDroppingKeys [RelCol.any cOrderKey, RelCol.any cExtPrice]
                |> Rel.materialize
              val hSql = RelSqlite.lastSql qHybridDb
              val hTel = Rel.lastTelemetry qHybridDb

              val () = need (#pushedFilter hTel, "hybrid query must push SQL filter")
              val () = need (#rowsFetched hTel = 5, "SQL filter should fetch 5 AIR rows out of 10")
              val () = need (!udfCalls > 0 andalso !udfCalls <= 5,
                             "UDF should execute only on SQL-fetched rows")
              val () = need (Rel.nrows qHybridDb = 3, "expected 3 hybrid rows")
              val () = need (relToSortedRowStrings qHybridDb = relToSortedRowStrings qHybridMem,
                             "hybrid SQL+UDF parity mismatch")
              val _ = qMem
            in
              (sql, tel, RelFmt.toString qDb, hSql, hTel, Rel.nrows qHybridDb)
            end)

        (* 3. Rel.rollup & Rel.cube with Agg.grouping bitmasks and Agg.filter *)
        val joinedMem =
          Rel.equijoin [RelCol.any cOrderKey] (ordersRel, lineitemEnriched)
          |> (fn j => Rel.equijoin [RelCol.any cNationKey] (j, nationRel))

        val cTotalCharge = RelCol.real "total_charge"
        val cReturnedCharge = RelCol.real "returned_charge"
        val cCnt = RelCol.int "cnt"
        val cGmask = RelCol.int "gmask"

        val olapAggs = [
          RelExpr.Agg.sum (cTotalCharge, cCharge),
          RelExpr.Agg.filter (RelExpr.eq (RelExpr.col cReturnFlag, RelExpr.litBool true),
                              RelExpr.Agg.sum (cReturnedCharge, cCharge)),
          RelExpr.Agg.count cCnt,
          RelExpr.Agg.grouping (cGmask, [RelCol.any cRegion, RelCol.any cShipMode])
        ]

        val rollupRel = Rel.rollup [RelCol.any cRegion, RelCol.any cShipMode] olapAggs joinedMem
        val rollupOrd =
          Rel.orderBy [RelExpr.Order.asc cGmask, RelExpr.Order.asc cRegion, RelExpr.Order.asc cShipMode] rollupRel
        val rollupMasks = vecToList (Rel.orderedGetCol cGmask rollupOrd)
        (* Grand total has gmask = 3 (both bits set), region subtotals have gmask = 1, detail rows have gmask = 0 *)
        val () = need (List.exists (fn m => m = 0) rollupMasks
                       andalso List.exists (fn m => m = 1) rollupMasks
                       andalso List.exists (fn m => m = 3) rollupMasks,
                       "rollup missing expected GROUPING() bitmasks 0, 1, 3")

        val cubePlan = Rel.cube [RelCol.any cRegion, RelCol.any cShipMode] olapAggs joinedMem
        val cubeLat = Rel.materializeWith (configWithLattice true) cubePlan
        val cubeNoLat = Rel.materializeWith (configWithLattice false) cubePlan
        val () = need (relToSortedRowStrings cubeLat = relToSortedRowStrings cubeNoLat,
                       "cube lattice optimization parity mismatch")

        val cubeOrd =
          Rel.orderBy [RelExpr.Order.asc cGmask, RelExpr.Order.asc cRegion, RelExpr.Order.asc cShipMode] cubeLat
        val cubeMasks = vecToList (Rel.orderedGetCol cGmask cubeOrd)
        (* Cube over 2 columns produces all 4 bitmasks: 0 (both), 1 (region), 2 (shipmode), 3 (grand total) *)
        val () = need (List.exists (fn m => m = 0) cubeMasks
                       andalso List.exists (fn m => m = 1) cubeMasks
                       andalso List.exists (fn m => m = 2) cubeMasks
                       andalso List.exists (fn m => m = 3) cubeMasks,
                       "cube missing expected GROUPING() bitmasks 0, 1, 2, 3")

        (* Verify grand total sum across cube equals sum of all charges *)
        val grandTotalOpt =
          List.foldl (fn ((m, s), acc) => if m = 3 then SOME s else acc) NONE
            (ListPair.zip (cubeMasks, vecToList (Rel.orderedGetCol cTotalCharge cubeOrd)))
        val expectedTotal =
          Vector.foldl (op +) 0.0 (Rel.getCol cCharge joinedMem)
        val () =
          case grandTotalOpt of
            SOME gt => need (approx (gt, expectedTotal), "cube grand total mismatch")
          | NONE => raise Fail "missing grand total row in cube"

        (* 4. JSON export & roundtrip via RelIo *)
        val cubeJson = RelIo.toJsonString cubeLat
        val () = need (String.isSubstring "\"gmask\"" cubeJson
                       andalso String.isSubstring "\"total_charge\"" cubeJson,
                       "JSON export missing expected fields")
        val jsonPath = OS.Path.concat (dir, "cube_summary.json")
        val () = writeText (jsonPath, cubeJson)

        val rollupDisplay =
          RelFmt.toStringWith
            {maxRows = 12, maxCols = 8, maxCellWidth = 20, ascii = true, showTypes = true, showFds = false}
            rollupRel
        val () = need (String.isSubstring "gmask" rollupDisplay
                       andalso String.isSubstring "total_charge" rollupDisplay,
                       "RelFmt table display missing expected columns")

        val () =
          print ("TPC-H OLAP & SQLite Pushdown Summary\n" ^
                 "  CSV inferred rows: nation=" ^ Int.toString (Rel.nrows nationRel) ^
                 " orders=" ^ Int.toString (Rel.nrows ordersRel) ^
                 " lineitem=" ^ Int.toString (Rel.nrows lineitemRel) ^ "\n" ^
                 "  SQLite pushdown SQL: " ^ pushdownSql ^ "\n" ^
                 "  Pushdown telemetry: rowsFetched=" ^ Int.toString (#rowsFetched pushdownTel) ^
                 " pushedCols=[" ^ String.concatWith "," (#pushedCols pushdownTel) ^ "]\n" ^
                 "  Hybrid SQL+UDF SQL: " ^ hybridSql ^
                 " (fetched=" ^ Int.toString (#rowsFetched hybridTel) ^
                 " -> final=" ^ Int.toString hybridRows ^ ")\n" ^
                 "  Cube rows (all 4 GROUPING masks): " ^ Int.toString (Rel.nrows cubeLat) ^
                 ", JSON bytes: " ^ Int.toString (String.size cubeJson) ^ "\n" ^
                 "  Pushdown result:\n" ^ pushdownTableStr ^ "\n" ^
                 "  Rollup (with GROUPING bitmasks & FILTER):\n" ^ rollupDisplay ^ "\n")

        val () =
          case outOpt of
            NONE => cleanupFiles dbPath
          | SOME d => print ("  saved: " ^ d ^ " (tpch_olap.db, cube_summary.json)\n")
      in
        ()
      end)

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: tpch_olap_and_sqlite_pushdown [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = TpchOlapAndSqlitePushdownExample.main ()
