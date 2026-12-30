(* libraries: test/unit sqlite *)
(* End-to-end and contract unit tests for lib/sqlite M9/M14 query planning &
   execution: ANALYZE / sqlite_stat1, index/covering/range/IN/OR-union plans,
   covering-index tracking across JOIN ON/USING/NATURAL, DP (<=8) & greedy (>8)
   join reordering preserving SELECT * order, non-equi RIGHT & FULL OUTER JOIN,
   HashAggregate collations, EXPLAIN QUERY PLAN, and O(1) streaming. *)
structure SqlitePlannerPublicTest =
struct
  val check = Expect.that

  fun fmtVal (v : SqliteValue.value) : string =
    case v of
      SqliteValue.Null => "NULL"
    | SqliteValue.Int n => Int64.toString n
    | SqliteValue.Real r => Real.toString r
    | SqliteValue.Text s => "'" ^ s ^ "'"
    | SqliteValue.Blob b => "<blob:" ^ Int.toString (Word8Vector.length b) ^ ">"

  fun queryStrings (db : Sqlite.db, sql : string) : string list =
    List.map (fn row =>
      String.concatWith "|" (List.map fmtVal (Sqlite.columnValues row)))
      (Sqlite.query (db, sql, []))

  fun testVtabProtocol () =
    let
      val rows = Vector.fromList
        [(1 : Int64.int, "alpha", 10),
         (2 : Int64.int, "beta", 20),
         (3 : Int64.int, "gamma", 30)]
      val modImpl = SqliteVtab.readOnlyModule (fn (_, _, _, _) =>
        {schemaSql = "CREATE TABLE x(k TEXT, v INT)",
         bestIndex = fn (info : SqliteVtab.index_info) =>
           let
             val usage =
               List.map (fn (c : SqliteVtab.index_constraint) =>
                 if #usable c andalso #cOp c = SqliteVtab.Eq andalso #col c = 0 then
                   {argvIndex = SOME 1, omit = true}
                 else {argvIndex = NONE, omit = false}) (#constraints info)
           in
             {usage = usage,
              idxNum = 1,
              idxStr = "eq_k",
              orderByConsumed = not (List.null (#orderBy info)),
              estimatedCost = 5.0,
              estimatedRows = 1,
              unique = true}
           end,
         openCursor = fn () =>
           let
             val idx = ref 0
             val target : string option ref = ref NONE
             fun advanceMatch () =
               let
                 fun loop () =
                   if !idx >= Vector.length rows then ()
                   else
                     case !target of
                       NONE => ()
                     | SOME t =>
                         if #2 (Vector.sub (rows, !idx)) = t then ()
                         else (idx := !idx + 1; loop ())
               in
                 loop ()
               end
           in
             {filter = fn (num, _, args) =>
                (idx := 0;
                 if num = 1 then
                   case args of
                     SqliteValue.Text t :: _ => target := SOME t
                   | _ => target := NONE
                 else target := NONE;
                 advanceMatch ()),
              next = fn () => (idx := !idx + 1; advanceMatch ()),
              eof = fn () => !idx >= Vector.length rows,
              column = fn col =>
                let val (_, k, v) = Vector.sub (rows, !idx)
                in if col = 0 then SqliteValue.Text k else SqliteValue.Int (Int64.fromInt v)
                end,
              rowid = fn () => #1 (Vector.sub (rows, !idx)),
              close = fn () => idx := Vector.length rows}
           end,
         update = NONE,
         beginTx = NONE,
         syncTx = NONE,
         commitTx = NONE,
         rollbackTx = NONE,
         savepoint = NONE,
         release = NONE,
         rollbackTo = NONE,
         rename = NONE,
         disconnect = fn () => (),
         destroy = fn () => ()})

      val () = check ("readOnlyModule create = NONE", not (Option.isSome (#create modImpl)))
      val dummyExec : SqliteVtab.exec_sql = fn _ => []
      val vt = #connect modImpl (dummyExec, "main", "x", [])
      val ip = #bestIndex vt
        {constraints = [{col = 0, cOp = SqliteVtab.Eq, usable = true}],
         orderBy = [{col = 1, desc = false}],
         colUsed = 0w3}
      val () = check ("bestIndex idxNum = 1, idxStr = eq_k",
        #idxNum ip = 1 andalso #idxStr ip = "eq_k" andalso #orderByConsumed ip andalso #unique ip)
      val cur = #openCursor vt ()
      val () = #filter cur (1, "eq_k", [SqliteValue.Text "beta"])
      val () = check ("vtab cursor positioned on beta",
        not (#eof cur ()) andalso
        #rowid cur () = 2 andalso
        SqliteValue.compare (#column cur 1, SqliteValue.Int 20) = EQUAL)
      val () = #next cur ()
      val () = check ("vtab cursor reaches eof", #eof cur ())
      val () = #close cur ()
      val () = #disconnect vt ()
    in
      ()
    end

  fun testPlanSignatures () =
    let
      val eqp : SqlitePlan.eqp_row =
        {id = 1, parent = 0, notused = 0, detail = "SCAN t"}
      val stepRow : SqlitePlan.plan_step =
        {addr = 0, opcode = "Init", p1 = 0, p2 = 0, p3 = 0, p4 = "", p5 = 0, comment = "Start"}
      val stat : SqlitePlan.stat1_entry =
        {table = "t", index = SOME "idx_t_a", stat = "1000 10"}
      val _ = (SqlitePlan.explainQueryPlan, SqlitePlan.explainSteps, SqlitePlan.prettyPlan,
               SqlitePlan.columnNames, SqlitePlan.paramCount, SqlitePlan.paramIndex,
               SqlitePlan.isReadOnly, SqlitePlan.step, SqlitePlan.reset, SqlitePlan.close)
      val () = check ("plan signature types accessible",
        #id eqp = 1 andalso #opcode stepRow = "Init" andalso #table stat = "t")
    in
      ()
    end

  fun testAnalyzeAndIndexPlans () =
    Sqlite.withMemory (fn db =>
      let
        val () = Sqlite.exec (db,
          "CREATE TABLE items(id INTEGER PRIMARY KEY, cat INT, grp INT, payload TEXT); " ^
          "CREATE INDEX idx_cat ON items(cat); " ^
          "CREATE INDEX idx_grp_cat ON items(grp, cat);")
        fun insertRows i =
          if i > 60 then ()
          else
            let
              val cat = i mod 30
              val grp = if i = 1 then 99 else 1
            in
              Sqlite.execParams (db, "INSERT INTO items VALUES (?1, ?2, ?3, ?4)",
                [SqliteValue.Int (Int64.fromInt i),
                 SqliteValue.Int (Int64.fromInt cat),
                 SqliteValue.Int (Int64.fromInt grp),
                 SqliteValue.Text ("p" ^ Int.toString i)]);
              insertRows (i + 1)
            end
        val () = insertRows 1
        val () = Sqlite.exec (db, "ANALYZE")
        val stats = queryStrings (db, "SELECT tbl, idx, stat FROM sqlite_stat1 ORDER BY tbl, idx")
        val () = check ("sqlite_stat1 populated by ANALYZE", List.length stats >= 2)

        val eqpCov = Sqlite.explainQueryPlan (db,
          "SELECT cat, grp FROM items WHERE grp = 1 AND cat >= 28")
        val eqpCovStr = String.concatWith "; " (List.map #detail eqpCov)
        val () = check ("EXPLAIN QUERY PLAN chooses covering index",
          String.isSubstring "COVERING INDEX" eqpCovStr)
        val covRes = queryStrings (db,
          "SELECT cat, grp FROM items WHERE grp = 1 AND cat >= 28 ORDER BY cat ASC")
        val () = check ("covering index range rows match",
          covRes = ["28|1", "28|1", "29|1", "29|1"])

        val inRes = queryStrings (db,
          "SELECT id, cat FROM items WHERE cat IN (29, 0, 29) ORDER BY id")
        val () = check ("IN-list multi-seek deduplicated",
          inRes = ["29|29", "30|0", "59|29", "60|0"])

        val orRes = queryStrings (db,
          "SELECT id FROM items WHERE grp = 99 OR cat = 0 ORDER BY id")
        val () = check ("OR union-by-rowid returns sorted distinct rows",
          orRes = ["1", "30", "60"])
      in
        ()
      end)

  fun testCoveringJoinAndJoinReorderingStar () =
    Sqlite.withMemory (fn db =>
      let
        (* Covering index on join ON/USING/NATURAL columns *)
        val () = Sqlite.exec (db,
          "CREATE TABLE ltbl(k INT, a INT, pad TEXT); " ^
          "CREATE TABLE rtbl(k INT, b INT, pad TEXT); " ^
          "CREATE INDEX idx_lk ON ltbl(k, a); " ^
          "CREATE INDEX idx_rk ON rtbl(k, b); " ^
          "INSERT INTO ltbl VALUES (1, 10, 'p1'), (2, 20, 'p2'); " ^
          "INSERT INTO rtbl VALUES (2, 200, 'q2'), (3, 300, 'q3');")
        val eqpJoinCov = Sqlite.explainQueryPlan (db,
          "SELECT ltbl.a, rtbl.b FROM ltbl JOIN rtbl ON ltbl.k = rtbl.k")
        val eqpJoinStr = String.concatWith "; " (List.map #detail eqpJoinCov)
        val () = check ("join uses covering indexes without dropping ON key",
          String.isSubstring "COVERING INDEX" eqpJoinStr)
        val joinOnRes = queryStrings (db,
          "SELECT ltbl.a, rtbl.b FROM ltbl JOIN rtbl ON ltbl.k = rtbl.k")
        val () = check ("covering join ON preserves ON column", joinOnRes = ["20|200"])
        val joinUsingRes = queryStrings (db,
          "SELECT a, b FROM ltbl JOIN rtbl USING(k)")
        val () = check ("covering join USING preserves join column", joinUsingRes = ["20|200"])

        (* DP join reordering (<=8 tables) where big is before small *)
        val () = Sqlite.exec (db,
          "CREATE TABLE big(id INTEGER PRIMARY KEY, bval TEXT); " ^
          "CREATE TABLE small(id INTEGER PRIMARY KEY, sval TEXT);")
        fun insBig i =
          if i > 40 then ()
          else (Sqlite.execParams (db, "INSERT INTO big VALUES (?1, ?2)",
                  [SqliteValue.Int (Int64.fromInt i), SqliteValue.Text ("B" ^ Int.toString i)]);
                insBig (i + 1))
        val () = insBig 1
        val () = Sqlite.exec (db, "INSERT INTO small VALUES (7, 'S7'); ANALYZE;")
        val dpCols =
          Sqlite.withStmt (db, "SELECT * FROM big JOIN small ON big.id = small.id") (fn st =>
            List.tabulate (Sqlite.columnCount st, fn i => Sqlite.columnName (st, i)))
        val () = check ("DP reordered join preserves SELECT * column names",
          dpCols = ["id", "bval", "id", "sval"])
        val dpRes = queryStrings (db, "SELECT * FROM big JOIN small ON big.id = small.id")
        val () = check ("DP reordered join preserves SELECT * column order",
          dpRes = ["7|'B7'|7|'S7'"])

        (* Greedy join reordering (>8 tables) *)
        val () = Sqlite.exec (db,
          "CREATE TABLE j1(k INT, c1 TEXT); CREATE TABLE j2(k INT, c2 TEXT); " ^
          "CREATE TABLE j3(k INT, c3 TEXT); CREATE TABLE j4(k INT, c4 TEXT); " ^
          "CREATE TABLE j5(k INT, c5 TEXT); CREATE TABLE j6(k INT, c6 TEXT); " ^
          "CREATE TABLE j7(k INT, c7 TEXT); CREATE TABLE j8(k INT, c8 TEXT); " ^
          "CREATE TABLE j9(k INT, c9 TEXT); " ^
          "INSERT INTO j1 VALUES (1,'a'),(2,'x'); INSERT INTO j2 VALUES (1,'b'),(2,'y'); " ^
          "INSERT INTO j3 VALUES (1,'c'); INSERT INTO j4 VALUES (1,'d'); " ^
          "INSERT INTO j5 VALUES (1,'e'); INSERT INTO j6 VALUES (1,'f'); " ^
          "INSERT INTO j7 VALUES (1,'g'); INSERT INTO j8 VALUES (1,'h'); " ^
          "INSERT INTO j9 VALUES (1,'i'); ANALYZE;")
        val greedyRes = queryStrings (db,
          "SELECT * FROM j1 JOIN j2 ON j1.k=j2.k JOIN j3 ON j2.k=j3.k " ^
          "JOIN j4 ON j3.k=j4.k JOIN j5 ON j4.k=j5.k JOIN j6 ON j5.k=j6.k " ^
          "JOIN j7 ON j6.k=j7.k JOIN j8 ON j7.k=j8.k JOIN j9 ON j8.k=j9.k")
        val () = check ("greedy 9-way join preserves SELECT * order",
          greedyRes = ["1|'a'|1|'b'|1|'c'|1|'d'|1|'e'|1|'f'|1|'g'|1|'h'|1|'i'"])
      in
        ()
      end)

  fun testNonEquiOuterJoins () =
    Sqlite.withMemory (fn db =>
      let
        val () = Sqlite.exec (db,
          "CREATE TABLE lx(a INT); CREATE TABLE rx(b INT); " ^
          "INSERT INTO lx VALUES (1), (5); " ^
          "INSERT INTO rx VALUES (0), (3), (10);")
        val rightRes = queryStrings (db,
          "SELECT lx.a, rx.b FROM lx RIGHT JOIN rx ON lx.a < rx.b ORDER BY rx.b, lx.a")
        val () = check ("non-equi RIGHT JOIN emits unmatched right rows",
          rightRes = ["NULL|0", "1|3", "1|10", "5|10"])
        val fullRes = queryStrings (db,
          "SELECT lx.a, rx.b FROM lx FULL OUTER JOIN rx ON lx.a > rx.b ORDER BY lx.a NULLS FIRST, rx.b NULLS FIRST")
        val () = check ("non-equi FULL OUTER JOIN emits unmatched left and right rows",
          fullRes = ["NULL|10", "1|0", "5|0", "5|3"])
        val () = Sqlite.exec (db, "DELETE FROM lx;")
        val emptyLeftRightRes = queryStrings (db,
          "SELECT lx.a, rx.b FROM lx RIGHT JOIN rx ON lx.a = rx.b ORDER BY rx.b")
        val () = check ("RIGHT JOIN with empty left table emits all right rows",
          emptyLeftRightRes = ["NULL|0", "NULL|3", "NULL|10"])
      in
        ()
      end)

  fun testHashAggregateCollationAndStreaming () =
    Sqlite.withMemory (fn db =>
      let
        val () = Sqlite.exec (db,
          "CREATE TABLE words(w TEXT COLLATE NOCASE, n INT); " ^
          "INSERT INTO words VALUES ('Apple', 1), ('apple', 2), ('APPLE', 3), ('Banana', 4), ('banana', 5);")
        val grpRes = queryStrings (db,
          "SELECT LOWER(w), COUNT(*), SUM(n) FROM words GROUP BY w ORDER BY LOWER(w)")
        val () = check ("HashAggregate respects table column COLLATE NOCASE",
          grpRes = ["'apple'|3|6", "'banana'|2|9"])

        val () = Sqlite.createCollation (db, "LEN_CMP", fn (a, b) =>
          Int.compare (String.size a, String.size b))
        val () = Sqlite.exec (db,
          "CREATE TABLE strs(s TEXT); INSERT INTO strs VALUES ('aa'), ('bb'), ('ccc');")
        val custRes = queryStrings (db,
          "SELECT LENGTH(s), COUNT(*) FROM strs GROUP BY s COLLATE LEN_CMP ORDER BY LENGTH(s)")
        val () = check ("HashAggregate respects custom collation GROUP BY",
          custRes = ["2|2", "3|1"])

        val () = Sqlite.withStmt (db, "SELECT n FROM words ORDER BY n") (fn st =>
          let
            val acc = Sqlite.fold (fn (r, s) => s + Sqlite.colInt64 (r, 0)) 0 st
          in
            check ("O(1) streaming fold sums prepared statement", acc = 15)
          end)
      in
        ()
      end)

  fun testAuditPlannerRegressions () =
    Sqlite.withMemory (fn db =>
      let
        fun raisesSqliteErr (sql : string) : bool =
          (ignore (Sqlite.query (db, sql, [])); false)
          handle Sqlite.SqliteError _ => true

        val () = Sqlite.exec (db,
          "CREATE TABLE pa (id INT, x TEXT); " ^
          "CREATE TABLE pb (id INT, y TEXT); " ^
          "INSERT INTO pa VALUES (1, 'z'), (2, 'm'), (3, 'a'); " ^
          "INSERT INTO pb VALUES (2, 'b2'), (3, 'b3'), (4, 'b4');")

        (* 1. ORDER BY ordinals, duplicate names, alias precedence, GROUP BY ordinals/aliases *)
        val () = check ("ORDER BY 1 and ORDER BY 2 work without crash",
          queryStrings (db, "SELECT id, x FROM pa ORDER BY 2") = ["3|'a'", "2|'m'", "1|'z'"] andalso
          queryStrings (db, "SELECT id, x FROM pa ORDER BY 1 DESC") = ["3|'a'", "2|'m'", "1|'z'"])
        val () = check ("ORDER BY ordinal on duplicate column names",
          queryStrings (db, "SELECT pa.id, pb.id FROM pa JOIN pb ON pa.id < pb.id ORDER BY 2 DESC, 1 ASC") =
          ["1|4", "2|4", "3|4", "1|3", "2|3", "1|2"])
        val () = check ("duplicate anonymous output names preserved across hidden-order trim",
          queryStrings (db, "SELECT 1 AS a, 2 AS a FROM pa ORDER BY x DESC LIMIT 1") = ["1|2"])
        val () = check ("ORDER BY bare alias beats fromCol; compound expr checks fromCol first then alias",
          queryStrings (db, "SELECT id AS y, x AS id FROM pa ORDER BY id") = ["3|'a'", "2|'m'", "1|'z'"] andalso
          queryStrings (db, "SELECT id AS y, x AS id FROM pa ORDER BY id || ''") = ["1|'z'", "2|'m'", "3|'a'"] andalso
          queryStrings (db, "SELECT id AS z FROM pa ORDER BY z + 1 DESC") = ["3", "2", "1"])
        val () = check ("GROUP BY ordinal and GROUP BY output alias",
          queryStrings (db, "SELECT id, count(*) FROM pa GROUP BY 1 ORDER BY 1 DESC") = ["3|1", "2|1", "1|1"] andalso
          queryStrings (db, "SELECT id + 1 AS k, count(*) FROM pa GROUP BY k ORDER BY k DESC") = ["4|1", "3|1", "2|1"])
        val () = check ("ORDER BY Int64.maxInt raises SqliteError without Overflow",
          raisesSqliteErr "SELECT id FROM pa ORDER BY 9223372036854775807")

        (* 2. SELECT DISTINCT ... ORDER BY non-selected column with LIMIT *)
        val () = check ("SELECT DISTINCT with ORDER BY non-selected column and LIMIT",
          queryStrings (db,
            "SELECT DISTINCT x FROM (SELECT 'b' AS x, 2 AS y UNION ALL SELECT 'a', 1 UNION ALL SELECT 'b', 3) ORDER BY y") =
          ["'a'", "'b'"] andalso
          queryStrings (db,
            "SELECT DISTINCT x FROM (SELECT 'b' AS x, 2 AS y UNION ALL SELECT 'a', 1 UNION ALL SELECT 'b', 3) ORDER BY y LIMIT 1") =
          ["'a'"])

        (* 3. Zero-local-ref WHERE predicates on multi-table INNER JOIN *)
        val () = check ("WHERE 1 = 0 on multi-table INNER JOIN returns empty",
          queryStrings (db, "SELECT * FROM pa JOIN pb ON pa.id = pb.id WHERE 1 = 0") = [])

        (* 4. USING / NATURAL JOIN SELECT * deduplication & COALESCE, LEFT JOIN soundness *)
        val usingCols =
          Sqlite.withStmt (db, "SELECT * FROM pa JOIN pb USING (id)") (fn st =>
            List.tabulate (Sqlite.columnCount st, fn i => Sqlite.columnName (st, i)))
        val qualStarCols =
          Sqlite.withStmt (db, "SELECT pa.*, pb.* FROM pa JOIN pb USING (id)") (fn st =>
            List.tabulate (Sqlite.columnCount st, fn i => Sqlite.columnName (st, i)))
        val () = check ("USING & NATURAL JOIN SELECT * deduplicates join column; pa.*, pb.* keeps all",
          usingCols = ["id", "x", "y"] andalso
          qualStarCols = ["id", "x", "id", "y"] andalso
          queryStrings (db, "SELECT * FROM pa NATURAL JOIN pb ORDER BY id") = ["2|'m'|'b2'", "3|'a'|'b3'"] andalso
          queryStrings (db, "SELECT * FROM pa FULL OUTER JOIN pb USING (id) ORDER BY id") =
          ["1|'z'|NULL", "2|'m'|'b2'", "3|'a'|'b3'", "4|NULL|'b4'"])
        val () = check ("LEFT JOIN USING WHERE id = 1 and WHERE (pb.y AND 0) IS NOT NULL preserve unmatched left row",
          queryStrings (db, "SELECT * FROM pa LEFT JOIN pb USING (id) WHERE id = 1") = ["1|'z'|NULL"] andalso
          List.length (queryStrings (db, "SELECT * FROM pa LEFT JOIN pb ON pa.id = pb.id WHERE (pb.y AND 0) IS NOT NULL")) = 3)

        (* 5. HashJoin COLLATE precedence and row-value tuple join *)
        val () = Sqlite.exec (db,
          "CREATE TABLE hj_l (k TEXT COLLATE NOCASE, v INT); " ^
          "CREATE TABLE hj_r (k TEXT COLLATE BINARY, w INT); " ^
          "INSERT INTO hj_l VALUES ('a', 1), ('A', 2); " ^
          "INSERT INTO hj_r VALUES ('a', 10);")
        val () = check ("HashJoin respects explicit RHS COLLATE BINARY over LHS column NOCASE",
          queryStrings (db, "SELECT hj_l.v, hj_r.w FROM hj_l JOIN hj_r ON hj_l.k = hj_r.k COLLATE BINARY") = ["1|10"])
        val () = check ("tuple equality join does not crash HashJoin",
          queryStrings (db, "SELECT pa.id, pb.id FROM pa JOIN pb ON (pa.id, pa.x) = (pb.id, 'm')") = ["2|2"])

        (* 6. Expression index literal storage class distinction (Int 2 vs Real 2.0) *)
        val () = Sqlite.exec (db,
          "CREATE TABLE t_ex (id INT, a INT); " ^
          "CREATE INDEX idx_div2 ON t_ex((a / 2)); " ^
          "INSERT INTO t_ex VALUES (1, 3), (2, 4);")
        val () = check ("expression index (a / 2) is not mis-used for a / 2.0 = 1.5",
          queryStrings (db, "SELECT id FROM t_ex WHERE a / 2.0 = 1.5") = ["1"])

        (* 7. Covering index tracks window frame bounds & correlated subquery ORDER BY/LIMIT *)
        val () = Sqlite.exec (db,
          "CREATE TABLE t_cov (id INTEGER PRIMARY KEY, a INT, c INT); " ^
          "CREATE INDEX idx_cov_a ON t_cov(a); " ^
          "INSERT INTO t_cov VALUES (1, 10, 0), (2, 20, 1), (3, 30, 0);")
        val () = check ("covering index tracks window frame PRECEDING column c",
          queryStrings (db,
            "SELECT a, sum(a) OVER (ORDER BY a ROWS BETWEEN c PRECEDING AND CURRENT ROW) FROM t_cov ORDER BY a") =
          ["10|10", "20|30", "30|30"])
        val covLimSql =
          "SELECT a, (SELECT 100 UNION ALL SELECT 200 LIMIT 1 OFFSET c) FROM t_cov ORDER BY a"
        val covLimEqp =
          String.concatWith "; " (List.map #detail (Sqlite.explainQueryPlan (db, covLimSql)))
        val () = check ("covering index tracks correlated subquery OFFSET column c",
          not (String.isSubstring "COVERING INDEX" covLimEqp) andalso
          queryStrings (db, covLimSql) = ["10|100", "20|200", "30|100"])

        (* 8. RowidRangeSeek with non-numeric bound *)
        val () = check ("RowidRangeSeek with id < 'abc' returns all integer rows",
          queryStrings (db, "SELECT id FROM t_cov WHERE id < 'abc' ORDER BY id") = ["1", "2", "3"])

        (* 9. Linear-time chained CTE compilation (25 CTEs) & CTE column count validation *)
        val cteChainSql =
          let
            fun mkDefs (i, acc) =
              if i > 24 then String.concatWith ", " (List.rev acc)
              else
                let
                  val def =
                    if i = 0 then "c0 AS (SELECT 1 AS v)"
                    else "c" ^ Int.toString i ^ " AS (SELECT v + 1 AS v FROM c" ^ Int.toString (i - 1) ^ ")"
                in
                  mkDefs (i + 1, def :: acc)
                end
          in
            "WITH " ^ mkDefs (0, []) ^ " SELECT v FROM c24"
          end
        val () = check ("25 chained CTEs compile quickly and return 25",
          queryStrings (db, cteChainSql) = ["25"])
        val () = check ("CTE explicit column count mismatch raises SqliteError",
          raisesSqliteErr "WITH bad(a, b) AS (SELECT 1) SELECT * FROM bad")

        (* 10. Subquery, inline CTE, and view table-alias / column-rename qualification *)
        val () = Sqlite.exec (db, "CREATE VIEW v_pa(vid, vx) AS SELECT id, x FROM pa")
        val () = check ("qualified column access on FromSubquery, joined subquery, CteInline, and View",
          queryStrings (db, "SELECT s.k FROM (SELECT 'alpha' AS k UNION ALL SELECT 'ALPHA') s") =
          ["'alpha'", "'ALPHA'"] andalso
          queryStrings (db, "SELECT pa.id, s.k FROM pa JOIN (SELECT 'a' AS k UNION ALL SELECT 'z') s ON pa.x = s.k ORDER BY pa.id") =
          ["1|'z'", "3|'a'"] andalso
          queryStrings (db, "WITH ci(ck) AS NOT MATERIALIZED (SELECT x FROM pa) SELECT ci.ck FROM ci ORDER BY ci.ck") =
          ["'a'", "'m'", "'z'"] andalso
          queryStrings (db, "SELECT v.vid, v.vx FROM v_pa v WHERE v.vid = 2") =
          ["2|'m'"])
      in
        ()
      end)

  val tests =
    Test.describe "sqlite-planner-public"
      [Test.it "vtab-protocol" testVtabProtocol,
       Test.it "plan-signatures" testPlanSignatures,
       Test.it "analyze-and-index-plans" testAnalyzeAndIndexPlans,
       Test.it "covering-join-and-join-order-star" testCoveringJoinAndJoinReorderingStar,
       Test.it "non-equi-right-and-full-outer-join" testNonEquiOuterJoins,
       Test.it "hash-aggregate-collation-and-streaming" testHashAggregateCollationAndStreaming,
       Test.it "audit-planner-regressions" testAuditPlannerRegressions]
end

structure SqlitePlannerPublicMain =
  Main (struct val name = "sqlite-planner-public" val tests = SqlitePlannerPublicTest.tests end)
val () = SqlitePlannerPublicMain.main ()
