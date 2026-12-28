(* libraries: test/unit collections sqlite relation *)
(* Black-box unit and regression tests for `RelSqlite`, SQL pushdown
   telemetry, hybrid SQL+UDF predicate splitting, cross-DB `:memory:`
   isolation, empty/null handling, and parity with in-memory `Rel`. *)
structure RelSqliteSuite =
struct
  infix 1 |>
  fun x |> f = f x
  val check = Expect.that

  val cId = RelCol.int "id"
  val cDept = RelCol.int "dept"
  val cName = RelCol.string "name"
  val cAmt = RelCol.real "amt"
  val cActive = RelCol.bool "active"
  val cDname = RelCol.string "dname"
  val cTotal = RelCol.real "total"
  val cCnt = RelCol.int "cnt"
  val cFiltSum = RelCol.real "filt_sum"
  val cDistCnt = RelCol.int "dist_cnt"

  fun vecToList v = Vector.foldr (op ::) [] v

  fun realOptEq (NONE, NONE) = true
    | realOptEq (SOME a, SOME b) = Real.abs (a - b) <= 1.0e~9
    | realOptEq _ = false

  fun sortByKey (rows : (int * 'a) list) : (int * 'a) list =
    ListSort.sort (fn ((k1, _), (k2, _)) => Int.compare (k1, k2)) rows

  fun seedDb (db : Sqlite.db) : Rel.t * Rel.t =
    let
      val () = Sqlite.exec (db,
        "CREATE TABLE emp (id INTEGER PRIMARY KEY, dept INTEGER, name TEXT, amt REAL, active INTEGER);" ^
        "CREATE TABLE dept (dept INTEGER PRIMARY KEY, dname TEXT);" ^
        "INSERT INTO emp VALUES " ^
        "  (1, 10, 'alice', 100.0, 1)," ^
        "  (2, 10, 'bob',   250.0, 0)," ^
        "  (3, 20, 'carol', 300.0, 1)," ^
        "  (4, 20, 'carol', 150.0, 1)," ^
        "  (5, 30, 'dave',   50.0, 0)," ^
        "  (6, 40, 'erin',  400.0, 1);" ^
        "INSERT INTO dept VALUES " ^
        "  (10, 'eng')," ^
        "  (20, 'sales')," ^
        "  (30, 'ops');")

      val empMem =
        Rel.fromColumns
          [RelCol.fromList cId [1, 2, 3, 4, 5, 6],
           RelCol.fromList cDept [10, 10, 20, 20, 30, 40],
           RelCol.fromList cName ["alice", "bob", "carol", "carol", "dave", "erin"],
           RelCol.fromList cAmt [100.0, 250.0, 300.0, 150.0, 50.0, 400.0],
           RelCol.fromList cActive [true, false, true, true, false, true]]
      val deptMem =
        Rel.fromColumns
          [RelCol.fromList cDept [10, 20, 30],
           RelCol.fromList cDname ["eng", "sales", "ops"]]
    in
      (empMem, deptMem)
    end

  val empCols = [RelCol.any cId, RelCol.any cDept, RelCol.any cName, RelCol.any cAmt, RelCol.any cActive]
  val deptCols = [RelCol.any cDept, RelCol.any cDname]

  fun empRows (r : Rel.t) =
    let val m = Rel.materialize r
    in
      sortByKey
        (ListPair.zip (vecToList (Rel.getCol cId m),
           ListPair.zip (vecToList (Rel.getCol cDept m),
             ListPair.zip (vecToList (Rel.getCol cName m),
               ListPair.zip (vecToList (Rel.getCol cAmt m),
                             vecToList (Rel.getCol cActive m))))))
    end

  fun empRowsEq (a, b) =
    List.length a = List.length b
    andalso ListPair.all (fn ((id1, (d1, (n1, (a1, act1)))), (id2, (d2, (n2, (a2, act2))))) =>
      id1 = id2 andalso d1 = d2 andalso n1 = n2 andalso Real.abs (a1 - a2) <= 1.0e~9 andalso act1 = act2) (a, b)

  fun testScanFromToTableAndLastSql () =
    Sqlite.withMemory (fn db =>
      let
        val (empMem, _) = seedDb db
        val fromTbl = RelSqlite.fromTable (db, "emp", empCols)
        val fromQ = RelSqlite.fromQuery (db, "SELECT id, dept, name, amt, active FROM emp WHERE id <= 3;", empCols)
        val scanQ = RelSqlite.scanQuery (db, "SELECT id, dept, name, amt, active FROM emp WHERE dept = 20;", empCols)
        val scanQFiltered =
          Rel.select (RelExpr.gt (RelExpr.col cAmt, RelExpr.litReal 200.0)) scanQ
          |> Rel.materialize

        val () = RelSqlite.toTable (db, "emp_copy", empMem)
        val roundtrip = RelSqlite.fromTable (db, "emp_copy", empCols)
      in
        check ("in-memory Rel lastSql is empty", RelSqlite.lastSql empMem = "");
        check ("fromTable matches in-memory emp", empRowsEq (empRows fromTbl, empRows empMem));
        check ("toTable/fromTable roundtrip matches", empRowsEq (empRows roundtrip, empRows empMem));
        check ("fromQuery strips semicolon and matches",
          List.map #1 (empRows fromQ) = [1, 2, 3]);
        check ("fromQuery lastSql non-empty", String.isSubstring "SELECT" (RelSqlite.lastSql fromQ));
        check ("scanQuery + pushdown filter",
          List.map #1 (empRows scanQFiltered) = [3]);
        check ("scanQuery + pushdown filter telemetry",
          #pushedFilter (Rel.lastTelemetry scanQFiltered)
          andalso #rowsFetched (Rel.lastTelemetry scanQFiltered) = 1
          andalso String.isSubstring "WHERE" (RelSqlite.lastSql scanQFiltered))
      end)

  fun testFullSqlPushdownTelemetryAndParity () =
    Sqlite.withMemory (fn db =>
      let
        val (empMem, deptMem) = seedDb db
        val empDb = RelSqlite.scanTable (db, "emp", empCols)
        val deptDb = RelSqlite.scanTable (db, "dept", deptCols)

        (* 1. WHERE + projection pruning *)
        val qWhere =
          empDb
          |> Rel.select (RelExpr.andb (RelExpr.ne (RelExpr.col cActive, RelExpr.litBool false),
                                       RelExpr.ge (RelExpr.col cAmt, RelExpr.litReal 150.0)))
          |> Rel.project [RelCol.any cId, RelCol.any cName]
          |> Rel.materialize
        val qWhereMem =
          empMem
          |> Rel.select (RelExpr.andb (RelExpr.ne (RelExpr.col cActive, RelExpr.litBool false),
                                       RelExpr.ge (RelExpr.col cAmt, RelExpr.litReal 150.0)))
          |> Rel.project [RelCol.any cId, RelCol.any cName]
          |> Rel.materialize
        val telWhere = Rel.lastTelemetry qWhere
        val () = check ("WHERE + project pushedFilter", #pushedFilter telWhere);
        val () = check ("WHERE + project pushedCols pruned",
          #pushedCols telWhere = ["id", "name"]);
        val () = Expect.eq Int.toString ("WHERE rowsFetched = 3", 3, fn () => #rowsFetched telWhere);
        val () = check ("WHERE parity with in-memory Rel",
          sortByKey (ListPair.zip (vecToList (Rel.getCol cId qWhere), vecToList (Rel.getCol cName qWhere)))
          = sortByKey (ListPair.zip (vecToList (Rel.getCol cId qWhereMem), vecToList (Rel.getCol cName qWhereMem))));

        (* 2. INNER JOIN pushdown *)
        val qInner =
          Rel.equijoin [RelCol.any cDept] (empDb, deptDb)
          |> Rel.select (RelExpr.eq (RelExpr.col cDname, RelExpr.litStr "sales"))
          |> Rel.materialize
        val qInnerMem =
          Rel.equijoin [RelCol.any cDept] (empMem, deptMem)
          |> Rel.select (RelExpr.eq (RelExpr.col cDname, RelExpr.litStr "sales"))
          |> Rel.materialize
        val telInner = Rel.lastTelemetry qInner
        val () = check ("INNER JOIN pushedJoin + pushedFilter",
          #pushedJoin telInner andalso #pushedFilter telInner
          andalso String.isSubstring "INNER JOIN" (RelSqlite.lastSql qInner));
        val () = Expect.eq Int.toString ("INNER JOIN rowsFetched = 2", 2, fn () => #rowsFetched telInner);
        val () = check ("INNER JOIN parity",
          ListSort.sort Int.compare (vecToList (Rel.getCol cId qInner))
          = ListSort.sort Int.compare (vecToList (Rel.getCol cId qInnerMem)));

        (* 3. LEFT JOIN pushdown (emp id=6 has dept=40 absent from dept) *)
        val qLeft = Rel.leftJoin [RelCol.any cDept] (empDb, deptDb) |> Rel.materialize
        val qLeftMem = Rel.leftJoin [RelCol.any cDept] (empMem, deptMem) |> Rel.materialize
        val telLeft = Rel.lastTelemetry qLeft
        val () = check ("LEFT JOIN pushedJoin",
          #pushedJoin telLeft andalso String.isSubstring "LEFT JOIN" (RelSqlite.lastSql qLeft));
        val () = check ("LEFT JOIN parity incl NULL dname",
          sortByKey (ListPair.zip (vecToList (Rel.getCol cId qLeft), vecToList (Rel.getColOpt cDname qLeft)))
          = sortByKey (ListPair.zip (vecToList (Rel.getCol cId qLeftMem), vecToList (Rel.getColOpt cDname qLeftMem))));

        (* 4. GROUP BY + HAVING + Agg.filter + Agg.countDistinct *)
        val aggs = [
          RelExpr.Agg.count cCnt,
          RelExpr.Agg.countDistinct (cDistCnt, RelCol.any cName),
          RelExpr.Agg.sum (cTotal, cAmt),
          RelExpr.Agg.filter (RelExpr.eq (RelExpr.col cActive, RelExpr.litBool true),
                              RelExpr.Agg.sum (cFiltSum, cAmt))
        ]
        val qGroupHaving =
          empDb
          |> Rel.groupBy [RelCol.any cDept] aggs
          |> Rel.select (RelExpr.ge (RelExpr.col cCnt, RelExpr.litInt 2))
          |> Rel.materialize
        val qGroupHavingMem =
          empMem
          |> Rel.groupBy [RelCol.any cDept] aggs
          |> Rel.select (RelExpr.ge (RelExpr.col cCnt, RelExpr.litInt 2))
          |> Rel.materialize
        val telGroup = Rel.lastTelemetry qGroupHaving
        fun grpSummary r =
          sortByKey
            (ListPair.zip (vecToList (Rel.getCol cDept r),
               ListPair.zip (vecToList (Rel.getCol cCnt r),
                 ListPair.zip (vecToList (Rel.getCol cDistCnt r),
                   ListPair.zip (vecToList (Rel.getColOpt cTotal r),
                                 vecToList (Rel.getColOpt cFiltSum r))))))
        fun grpSummaryEq (a, b) =
          List.length a = List.length b
          andalso ListPair.all (fn ((d1, (c1, (dc1, (t1, f1)))), (d2, (c2, (dc2, (t2, f2))))) =>
            d1 = d2 andalso c1 = c2 andalso dc1 = dc2 andalso realOptEq (t1, t2) andalso realOptEq (f1, f2)) (a, b)
        val () = check ("GROUP BY + HAVING pushedGroupBy & pushedFilter",
          #pushedGroupBy telGroup andalso #pushedFilter telGroup);
        val () = check ("GROUP BY SQL uses FILTER and COUNT(DISTINCT)",
          String.isSubstring "GROUP BY" (RelSqlite.lastSql qGroupHaving)
          andalso String.isSubstring "COUNT(DISTINCT" (RelSqlite.lastSql qGroupHaving)
          andalso String.isSubstring "FILTER (WHERE" (RelSqlite.lastSql qGroupHaving));
        val () = check ("GROUP BY + HAVING + Agg.filter + countDistinct parity",
          grpSummaryEq (grpSummary qGroupHaving, grpSummary qGroupHavingMem));

        (* 5. DISTINCT pushdown *)
        val qDist =
          empDb
          |> Rel.projectDroppingKeys [RelCol.any cName]
          |> Rel.materialize
        val qDistMem =
          empMem
          |> Rel.projectDroppingKeys [RelCol.any cName]
          |> Rel.materialize
        val () = check ("DISTINCT SQL pushdown",
          String.isSubstring "SELECT DISTINCT" (RelSqlite.lastSql qDist));
        val () = check ("DISTINCT parity",
          ListSort.sort String.compare (vecToList (Rel.getCol cName qDist))
          = ListSort.sort String.compare (vecToList (Rel.getCol cName qDistMem)));

        (* 6. ORDER BY + LIMIT pushdown *)
        val qOrderHead =
          empDb
          |> Rel.orderBy [RelExpr.Order.desc cAmt]
          |> Rel.orderedHead 2
        val qOrderHeadMem =
          empMem
          |> Rel.orderBy [RelExpr.Order.desc cAmt]
          |> Rel.orderedHead 2
        val () = check ("orderBy + orderedHead parity",
          vecToList (Rel.orderedGetCol cId qOrderHead)
          = vecToList (Rel.orderedGetCol cId qOrderHeadMem));

        val qLimit = empDb |> Rel.limit 3 |> Rel.materialize
        val () = check ("Rel.limit pushes LIMIT telemetry",
          #pushedLimit (Rel.lastTelemetry qLimit) = SOME 3
          andalso #rowsFetched (Rel.lastTelemetry qLimit) = 3
          andalso String.isSubstring "LIMIT 3" (RelSqlite.lastSql qLimit));

        (* Direct backendSource ORDER BY + LIMIT negotiation *)
        val RelPlan.BackendSource bs0 = RelSqlite.backendSource (db, "emp", empCols)
        val bsSortedOpt = #tryPush bs0 (RelPlan.PushSort [RelExpr.Order.desc cAmt])
        val bsLimitedOpt =
          case bsSortedOpt of
            SOME (RelPlan.BackendSource bs1) => #tryPush bs1 (RelPlan.PushLimit 2)
          | NONE => NONE
      in
        case bsLimitedOpt of
          NONE => Expect.fail "expected PushSort + PushLimit to succeed on RelSqlite.backendSource"
        | SOME (RelPlan.BackendSource bs2) =>
            let
              val (colsOut, nrOut, telOut) = #execute bs2 ()
              val rOut = Rel.fromColumns colsOut
            in
              Expect.eq Int.toString ("ORDER BY + LIMIT nrows", 2, fn () => nrOut);
              check ("ORDER BY + LIMIT telemetry",
                #pushedLimit telOut = SOME 2
                andalso String.isSubstring "ORDER BY" (#backendDetail telOut)
                andalso String.isSubstring "LIMIT 2" (#backendDetail telOut));
              check ("ORDER BY + LIMIT top 2 ids", vecToList (Rel.getCol cId rOut) = [6, 3])
            end
      end)

  fun testHybridSqlUdfPredicateSplitting () =
    Sqlite.withMemory (fn db =>
      let
        val nRows = 200
        val () = Sqlite.exec (db, "CREATE TABLE nums (id INTEGER PRIMARY KEY, bucket INTEGER, val REAL);")
        val () = Sqlite.withTransaction db SqliteSql.TxImmediate (fn txDb =>
          Sqlite.withStmt (txDb, "INSERT INTO nums VALUES (?1, ?2, ?3)") (fn st =>
            let
              fun loop i =
                if i >= nRows then ()
                else
                  (Sqlite.reset st;
                   Sqlite.bindInt (st, 1, i);
                   Sqlite.bindInt (st, 2, i mod 10);
                   Sqlite.bindReal (st, 3, Real.fromInt i * 1.5);
                   ignore (Sqlite.step st);
                   loop (i + 1))
            in
              loop 0
            end))

        val cBucket = RelCol.int "bucket"
        val cVal = RelCol.real "val"
        val cols = [RelCol.any cId, RelCol.any cBucket, RelCol.any cVal]
        val scan = RelSqlite.scanTable (db, "nums", cols)
        val mem = RelSqlite.fromTable (db, "nums", cols)

        (* SQL part selects bucket = 3 (20 rows out of 200); UDF residual keeps id mod 4 = 3 (10 rows) *)
        val udfInvocations = ref 0
        val hybridPredDb =
          RelExpr.andb
            (RelExpr.eq (RelExpr.col cBucket, RelExpr.litInt 3),
             RelExpr.map (fn id => (udfInvocations := !udfInvocations + 1; id mod 4 = 3)) (RelExpr.col cId))
        val hybridPredMem =
          RelExpr.andb
            (RelExpr.eq (RelExpr.col cBucket, RelExpr.litInt 3),
             RelExpr.map (fn id => id mod 4 = 3) (RelExpr.col cId))

        val resDb = scan |> Rel.select hybridPredDb |> Rel.materialize
        val resMem = mem |> Rel.select hybridPredMem |> Rel.materialize
        val tel = Rel.lastTelemetry resDb
      in
        check ("hybrid splitting pushed SQL filter", #pushedFilter tel);
        Expect.eq Int.toString ("hybrid splitting fetched only SQL-matching rows (20 < 200)",
          20, fn () => #rowsFetched tel);
        check ("UDF ran only on fetched subset (<= 20, < 200)",
          !udfInvocations > 0 andalso !udfInvocations <= 20);
        check ("hybrid SQL+UDF result parity with in-memory Rel",
          ListSort.sort Int.compare (vecToList (Rel.getCol cId resDb))
          = ListSort.sort Int.compare (vecToList (Rel.getCol cId resMem)));
        Expect.eq Int.toString ("hybrid result count", 10, fn () => Rel.nrows resDb)
      end)

  fun testCrossDbMemoryIsolation () =
    Sqlite.withMemory (fn db1 =>
      Sqlite.withMemory (fn db2 =>
        let
          val () = Sqlite.exec (db1,
            "CREATE TABLE items (id INTEGER PRIMARY KEY, tag TEXT);" ^
            "INSERT INTO items VALUES (1, 'left1'), (2, 'left2');")
          val () = Sqlite.exec (db2,
            "CREATE TABLE items (id INTEGER PRIMARY KEY, score REAL);" ^
            "INSERT INTO items VALUES (2, 20.5), (3, 30.5);")

          val cTag = RelCol.string "tag"
          val cScore = RelCol.real "score"

          val RelPlan.BackendSource bs1 = RelSqlite.backendSource (db1, "items", [RelCol.any cId, RelCol.any cTag])
          val RelPlan.BackendSource bs2 = RelSqlite.backendSource (db2, "items", [RelCol.any cId, RelCol.any cScore])

          val s1 = RelSqlite.scanTable (db1, "items", [RelCol.any cId, RelCol.any cTag])
          val s2 = RelSqlite.scanTable (db2, "items", [RelCol.any cId, RelCol.any cScore])

          val joined = Rel.equijoin [RelCol.any cId] (s1, s2) |> Rel.materialize
          val tel = Rel.lastTelemetry joined
        in
          check ("two :memory: dbs have distinct backendId", #backendId bs1 <> #backendId bs2);
          check ("cross-DB join is NOT pushed to one SQLite conn", not (#pushedJoin tel));
          Expect.eq Int.toString ("cross-DB join nrows = 1", 1, fn () => Rel.nrows joined);
          check ("cross-DB join values",
            vecToList (Rel.getCol cId joined) = [2]
            andalso vecToList (Rel.getCol cTag joined) = ["left2"]
            andalso realOptEq (SOME 20.5, SOME (Vector.sub (Rel.getCol cScore joined, 0))))
        end))

  fun testEmptyTableAndNullHandling () =
    Sqlite.withMemory (fn db =>
      let
        val cI64 = RelCol.int64 "i64"
        val cDt = RelCol.date "dt"
        val d1 =
          Vector.sub (Rel.getCol cDt (RelSqlite.fromQuery (db, "SELECT '2026-05-15' AS dt", [RelCol.any cDt])), 0)

        (* Empty table *)
        val () = Sqlite.exec (db, "CREATE TABLE empty_t (id INTEGER, amt REAL, name TEXT);")
        val emptyCols = [RelCol.any cId, RelCol.any cAmt, RelCol.any cName]
        val emptyScan = RelSqlite.scanTable (db, "empty_t", emptyCols) |> Rel.materialize
        val emptyFrom = RelSqlite.fromTable (db, "empty_t", emptyCols)
        val emptyAgg =
          RelSqlite.scanTable (db, "empty_t", emptyCols)
          |> Rel.groupBy [RelCol.any cId] [RelExpr.Agg.count cCnt]
          |> Rel.materialize

        val () = Expect.eq Int.toString ("empty scanTable nrows", 0, fn () => Rel.nrows emptyScan)
        val () = Expect.eq Int.toString ("empty fromTable nrows", 0, fn () => Rel.nrows emptyFrom)
        val () = Expect.eq Int.toString ("empty groupBy nrows", 0, fn () => Rel.nrows emptyAgg)

        (* Empty relation toTable/fromTable roundtrip *)
        val emptyMem = Rel.empty emptyCols
        val () = RelSqlite.toTable (db, "empty_roundtrip", emptyMem)
        val emptyRt = RelSqlite.fromTable (db, "empty_roundtrip", emptyCols)
        val () = Expect.eq Int.toString ("empty toTable/fromTable roundtrip", 0, fn () => Rel.nrows emptyRt)

        (* Null handling across all 6 SQL-supported column kinds *)
        val nullMem =
          Rel.fromColumns
            [RelCol.fromOptList cId [SOME 1, NONE, SOME 3],
             RelCol.fromOptList cI64 [SOME 100, SOME 200, NONE],
             RelCol.fromOptList cAmt [NONE, SOME 2.5, SOME 3.5],
             RelCol.fromOptList cActive [SOME true, NONE, SOME false],
             RelCol.fromOptList cName [SOME "x", NONE, SOME "z"],
             RelCol.fromOptList cDt [SOME d1, NONE, NONE]]
        val nullCols =
          [RelCol.any cId, RelCol.any cI64, RelCol.any cAmt,
           RelCol.any cActive, RelCol.any cName, RelCol.any cDt]
        val () = RelSqlite.toTable (db, "nulls_t", nullMem)
        val nullDb = RelSqlite.fromTable (db, "nulls_t", nullCols)
        val nullFiltered =
          RelSqlite.scanTable (db, "nulls_t", nullCols)
          |> Rel.select (RelExpr.isNull (RelExpr.col cName))
          |> Rel.materialize
        val nullCntAgg =
          RelSqlite.scanTable (db, "nulls_t", nullCols)
          |> Rel.aggAll [RelExpr.Agg.count cCnt,
                         RelExpr.Agg.countNonNull (cDistCnt, RelCol.any cDt)]
          |> Rel.materialize
      in
        check ("null roundtrip int", vecToList (Rel.getColOpt cId nullDb) = [SOME 1, NONE, SOME 3]);
        check ("null roundtrip int64",
          vecToList (Rel.getColOpt cI64 nullDb) = [SOME (100 : Int64.int), SOME (200 : Int64.int), NONE]);
        check ("null roundtrip real",
          ListPair.all realOptEq (vecToList (Rel.getColOpt cAmt nullDb), [NONE, SOME 2.5, SOME 3.5]));
        check ("null roundtrip bool",
          vecToList (Rel.getColOpt cActive nullDb) = [SOME true, NONE, SOME false]);
        check ("null roundtrip string",
          vecToList (Rel.getColOpt cName nullDb) = [SOME "x", NONE, SOME "z"]);
        check ("null roundtrip date",
          vecToList (Rel.getColOpt cDt nullDb) = [SOME d1, NONE, NONE]);
        Expect.eq Int.toString ("isNull pushdown count", 1, fn () => Rel.nrows nullFiltered);
        check ("count(*) vs count(dt) pushdown",
          vecToList (Rel.getCol cCnt nullCntAgg) = [3]
          andalso vecToList (Rel.getCol cDistCnt nullCntAgg) = [1])
      end)

  fun testSecurityAndPushdownRegressions () =
    Sqlite.withMemory (fn db =>
      let
        val (empMem, _) = seedDb db
        val empDb = RelSqlite.scanTable (db, "emp", empCols)

        fun isSchemaError (Rel.SchemaError _) = true | isSchemaError _ = false
        fun isExecError (Rel.ExecError _) = true | isExecError _ = false

        (* 1. Reject empty & NUL-byte SQL identifiers *)
        val () = Expect.raises ("reject empty tableName in scanTable", isSchemaError,
          fn () => RelSqlite.scanTable (db, "", empCols))
        val () = Expect.raises ("reject NUL byte tableName in scanTable", isSchemaError,
          fn () => RelSqlite.scanTable (db, "emp\000; DROP TABLE emp", empCols))
        val () = Expect.raises ("reject NUL byte tableName in toTable", isSchemaError,
          fn () => RelSqlite.toTable (db, "bad\000name", empMem))
        val () = Expect.raises ("reject NUL byte colName in fromTable", isSchemaError,
          fn () => RelSqlite.fromTable (db, "emp", [RelCol.any (RelCol.int "id\000x")]))

        (* 2. Quoted identifiers with embedded double quotes and spaces *)
        val cWeirdCol = RelCol.string "col \"one\""
        val rWeird = Rel.fromColumns [
          RelCol.fromList cId [1, 2],
          RelCol.fromList cWeirdCol ["a'b; DROP TABLE emp; --", "normal"]
        ]
        val weirdTbl = "weird \"table\" name"
        val () = RelSqlite.toTable (db, weirdTbl, rWeird)
        val weirdScan = RelSqlite.scanTable (db, weirdTbl, [RelCol.any cId, RelCol.any cWeirdCol])
        val injProbe =
          weirdScan
          |> Rel.select (RelExpr.eq (RelExpr.col cWeirdCol, RelExpr.litStr "a'b; DROP TABLE emp; --"))
          |> Rel.materialize
        val injNoMatch =
          empDb
          |> Rel.select (RelExpr.eq (RelExpr.col cName, RelExpr.litStr "alice' OR '1'='1"))
          |> Rel.materialize
        val containsQuote =
          weirdScan
          |> Rel.select (RelExpr.strContains (RelExpr.col cWeirdCol, "'"))
          |> Rel.materialize
        val inQuotes =
          weirdScan
          |> Rel.select (RelExpr.isIn (RelExpr.col cWeirdCol, ["a'b; DROP TABLE emp; --", "x'y"]))
          |> Rel.materialize

        (* 3. Non-finite float literal (+inf / -inf) must not emit invalid SQL `Inf` column *)
        val posInf = 1.0 / 0.0
        val negInf = ~1.0 / 0.0
        val infDb = empDb |> Rel.select (RelExpr.lt (RelExpr.col cAmt, RelExpr.litReal posInf)) |> Rel.materialize
        val negInfDb = empDb |> Rel.select (RelExpr.gt (RelExpr.col cAmt, RelExpr.litReal negInf)) |> Rel.materialize

        (* 4. Negative divInt / modInt must preserve SML floor semantics (~7 div 2 = ~4, ~7 mod 2 = 1) *)
        val () = Sqlite.exec (db, "CREATE TABLE negs (id INTEGER, x INTEGER); INSERT INTO negs VALUES (1, -7), (2, -6), (3, 7);")
        val cX = RelCol.int "x"
        val negCols = [RelCol.any cId, RelCol.any cX]
        val negDb = RelSqlite.scanTable (db, "negs", negCols)
        val negMem = RelSqlite.fromTable (db, "negs", negCols)
        val divPred = RelExpr.eq (RelExpr.divInt (RelExpr.col cX, RelExpr.litInt 2), RelExpr.litInt ~4)
        val modPred = RelExpr.eq (RelExpr.modInt (RelExpr.col cX, RelExpr.litInt 2), RelExpr.litInt 1)
        val divResDb = negDb |> Rel.select divPred |> Rel.materialize
        val divResMem = negMem |> Rel.select divPred |> Rel.materialize
        val modResDb = negDb |> Rel.select modPred |> Rel.materialize
        val modResMem = negMem |> Rel.select modPred |> Rel.materialize

        (* 5. Invalid date string >= 10 chars raises Rel.ExecError cleanly *)
        val () = Sqlite.exec (db, "CREATE TABLE bad_dates (dt TEXT); INSERT INTO bad_dates VALUES ('not-a-valid-date-at-all');")
        val cDt = RelCol.date "dt"
      in
        check ("parameterized filter matches quote/injection payload without interpolating it",
          Rel.nrows injProbe = 1
          andalso vecToList (Rel.getCol cId injProbe) = [1]
          andalso #pushedFilter (Rel.lastTelemetry injProbe)
          andalso not (String.isSubstring "DROP TABLE" (RelSqlite.lastSql injProbe))
          andalso Rel.nrows injNoMatch = 0
          andalso Rel.nrows (RelSqlite.fromTable (db, "emp", empCols)) = 6);
        check ("parameterized strContains and isIn handle single quotes",
          vecToList (Rel.getCol cId containsQuote) = [1]
          andalso vecToList (Rel.getCol cId inQuotes) = [1]);
        check ("non-finite float literal (+inf/-inf) falls back safely",
          Rel.nrows infDb = 6 andalso Rel.nrows negInfDb = 6);
        check ("negative divInt and modInt match SML floor semantics on SQLite scan",
          vecToList (Rel.getCol cId divResDb) = [1]
          andalso vecToList (Rel.getCol cId divResDb) = vecToList (Rel.getCol cId divResMem)
          andalso ListSort.sort Int.compare (vecToList (Rel.getCol cId modResDb))
                  = ListSort.sort Int.compare (vecToList (Rel.getCol cId modResMem))
          andalso ListSort.sort Int.compare (vecToList (Rel.getCol cId modResDb)) = [1, 3]);
        Expect.raises ("invalid date text >= 10 chars raises Rel.ExecError", isExecError,
          fn () => RelSqlite.fromTable (db, "bad_dates", [RelCol.any cDt]))
      end)

  val tests =
    Test.describe "relation/sqlite"
      [Test.it "scan-from-to-table-and-last-sql" testScanFromToTableAndLastSql,
       Test.it "full-sql-pushdown-telemetry-and-parity" testFullSqlPushdownTelemetryAndParity,
       Test.it "hybrid-sql-udf-predicate-splitting" testHybridSqlUdfPredicateSplitting,
       Test.it "cross-db-memory-isolation" testCrossDbMemoryIsolation,
       Test.it "empty-table-and-null-handling" testEmptyTableAndNullHandling,
       Test.it "security-and-pushdown-regressions" testSecurityAndPushdownRegressions]
end

structure RelSqliteSuiteMain = Main (struct val name = "relation/sqlite" val tests = RelSqliteSuite.tests end)
val () = RelSqliteSuiteMain.main ()
