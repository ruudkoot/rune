(* libraries: test/unit sqlite *)
(* End-to-end and AST contract tests for lib/sqlite M11: SQLite 3.45 window
   functions (ranking, value, aggregates, custom window UDFs, FILTER, ROWS/
   RANGE/GROUPS frames, EXCLUDE clauses, named WINDOW inheritance/cycles),
   WITH [RECURSIVE] CTEs (Fibonacci, cyclic graph reachability, MATERIALIZED/
   NOT MATERIALIZED, disallowed recursive aggregates/windows/multi-ref),
   compound query precedence, correlated subqueries, and ORDER BY NULLS FIRST/
   LAST. *)
structure SqliteWindowCteTest =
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

  fun raisesSqliteError (db : Sqlite.db, sql : string) : bool =
    (ignore (Sqlite.query (db, sql, [])); false)
    handle Sqlite.SqliteError _ => true

  fun roundTrip (label : string, sql : string) : SqliteSql.stmt =
    let
      val st1 = SqliteSql.parseOne sql
      val fmt = SqliteSql.formatStmt st1
      val st2 = SqliteSql.parseOne fmt
      val fmt2 = SqliteSql.formatStmt st2
    in
      check (label ^ " round-trip", fmt = fmt2);
      st1
    end

  fun testWindowAstAndFrames () =
    let
      val st1 = roundTrip ("ranking and value windows",
        "SELECT id, ROW_NUMBER() OVER (PARTITION BY p ORDER BY o ASC NULLS FIRST), " ^
        "RANK() OVER (PARTITION BY p ORDER BY o DESC NULLS LAST), " ^
        "DENSE_RANK() OVER (ORDER BY o), " ^
        "NTILE(4) OVER (PARTITION BY p ORDER BY id), " ^
        "PERCENT_RANK() OVER (ORDER BY o), " ^
        "CUME_DIST() OVER (ORDER BY o), " ^
        "LAG(v, 2, -1) OVER (PARTITION BY p ORDER BY id), " ^
        "LEAD(v, 1, 0) OVER (PARTITION BY p ORDER BY id) FROM t")
      val () =
        case st1 of
          SqliteSql.SSelect (SqliteSql.SelectStmt
            {head = SqliteSql.SelectCore {columns, ...}, ...}) =>
            check ("9 window/result columns parsed", List.length columns = 9)
        | _ => check ("9 window/result columns parsed", false)

      val st2 = roundTrip ("frames ROWS/RANGE/GROUPS and EXCLUDE",
        "SELECT FIRST_VALUE(v) OVER (ORDER BY o ROWS BETWEEN 1 PRECEDING AND 1 FOLLOWING EXCLUDE CURRENT ROW), " ^
        "LAST_VALUE(v) OVER (ORDER BY o RANGE BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW EXCLUDE GROUP), " ^
        "NTH_VALUE(v, 2) OVER (ORDER BY o GROUPS BETWEEN 1 PRECEDING AND 2 FOLLOWING EXCLUDE TIES), " ^
        "SUM(v) FILTER (WHERE v > 0) OVER (ORDER BY o RANGE BETWEEN 1.5 PRECEDING AND 1.5 FOLLOWING EXCLUDE NO OTHERS), " ^
        "COUNT(*) OVER (ORDER BY id ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING) FROM t")
      val () =
        case st2 of
          SqliteSql.SSelect (SqliteSql.SelectStmt
            {head = SqliteSql.SelectCore {columns, ...}, ...}) =>
            (case List.nth (columns, 0) of
               SqliteSql.ResExpr (SqliteSql.ECall
                 {over = SOME (SqliteSql.WindowSpec {frame = SOME fr, ...}), ...}, _) =>
                 check ("ROWS frame + EXCLUDE CURRENT ROW AST",
                   #frameUnit fr = SqliteSql.FrameRows andalso
                   #exclude fr = SqliteSql.ExcludeCurrentRow)
             | _ => check ("ROWS frame + EXCLUDE CURRENT ROW AST", false))
        | _ => check ("frames AST", false)
    in
      ()
    end

  fun testWindowExecutionAndFrames () =
    Sqlite.withMemory (fn db =>
      let
        val () = Sqlite.exec (db,
          "CREATE TABLE scores(id INT, grp TEXT, val INT); " ^
          "INSERT INTO scores VALUES " ^
          "(1, 'a', 10), (2, 'a', 10), (3, 'a', 25), (4, 'a', 30), " ^
          "(5, 'b', 5), (6, 'b', NULL);")

        val rankRes = queryStrings (db,
          "SELECT id, ROW_NUMBER() OVER w, RANK() OVER w, DENSE_RANK() OVER w, " ^
          "NTILE(2) OVER (PARTITION BY grp ORDER BY id), " ^
          "LAG(val, 1, -1) OVER (PARTITION BY grp ORDER BY id), " ^
          "LEAD(val, 1, 999) OVER (PARTITION BY grp ORDER BY id) " ^
          "FROM scores WHERE grp = 'a' " ^
          "WINDOW w AS (PARTITION BY grp ORDER BY val ASC) " ^
          "ORDER BY id")
        val () = check ("ranking + NTILE + LAG/LEAD",
          rankRes =
          ["1|1|1|1|1|~1|10",
           "2|2|1|1|1|10|25",
           "3|3|3|2|2|10|30",
           "4|4|4|3|2|25|999"])

        val distRes = queryStrings (db,
          "SELECT id, ROUND(PERCENT_RANK() OVER (ORDER BY val), 2), " ^
          "ROUND(CUME_DIST() OVER (ORDER BY val), 2) " ^
          "FROM scores WHERE grp = 'a' ORDER BY id")
        val () = check ("PERCENT_RANK & CUME_DIST",
          distRes =
          ["1|0|0.5",
           "2|0|0.5",
           "3|0.67|0.75",
           "4|1|1"])

        val valRes = queryStrings (db,
          "SELECT id, " ^
          "FIRST_VALUE(val) OVER (ORDER BY id ROWS BETWEEN 1 PRECEDING AND 1 FOLLOWING), " ^
          "LAST_VALUE(val) OVER (ORDER BY id ROWS BETWEEN 1 PRECEDING AND 1 FOLLOWING), " ^
          "NTH_VALUE(val, 2) OVER (ORDER BY id ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) " ^
          "FROM scores WHERE grp = 'a' ORDER BY id")
        val () = check ("FIRST_VALUE / LAST_VALUE / NTH_VALUE",
          valRes =
          ["1|10|10|NULL",
           "2|10|25|10",
           "3|10|30|10",
           "4|25|30|10"])

        (* ROWS / RANGE / GROUPS + EXCLUDE variants + FILTER *)
        val exclRes = queryStrings (db,
          "SELECT id, " ^
          "SUM(val) OVER (ORDER BY val ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING EXCLUDE NO OTHERS), " ^
          "SUM(val) OVER (ORDER BY val ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING EXCLUDE CURRENT ROW), " ^
          "SUM(val) OVER (ORDER BY val ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING EXCLUDE GROUP), " ^
          "SUM(val) OVER (ORDER BY val ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING EXCLUDE TIES), " ^
          "COUNT(*) FILTER (WHERE val >= 20) OVER () " ^
          "FROM scores WHERE grp = 'a' ORDER BY id")
        val () = check ("EXCLUDE NO OTHERS/CURRENT ROW/GROUP/TIES + FILTER",
          exclRes =
          ["1|75|65|55|65|2",
           "2|75|65|55|65|2",
           "3|75|50|50|75|2",
           "4|75|45|45|75|2"])

        val rangeGroupsRes = queryStrings (db,
          "SELECT id, " ^
          "SUM(val) OVER (ORDER BY val RANGE BETWEEN 5 PRECEDING AND 5 FOLLOWING), " ^
          "SUM(val) OVER (ORDER BY val GROUPS BETWEEN 1 PRECEDING AND 0 FOLLOWING), " ^
          "GROUP_CONCAT(val, NULL) OVER (ORDER BY id ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) " ^
          "FROM scores WHERE grp = 'a' ORDER BY id")
        val () = check ("RANGE + GROUPS + GROUP_CONCAT(val, NULL)",
          rangeGroupsRes =
          ["1|20|20|'10'",
           "2|20|20|'1010'",
           "3|55|45|'101025'",
           "4|55|55|'10102530'"])

        (* Custom moving window UDF *)
        val () = Sqlite.createWindowFn (db,
          {name = "wsum2", arity = SOME 1, deterministic = true},
          fn () =>
            let val total = ref (0 : Int64.int)
            in
              {step = fn vs => (case vs of SqliteValue.Int x :: _ => total := !total + x | _ => ()),
               inverse = fn vs => (case vs of SqliteValue.Int x :: _ => total := !total - x | _ => ()),
               value = fn () => SqliteValue.Int (!total),
               final = fn () => SqliteValue.Int (!total)}
            end)
        val udfWinRes = queryStrings (db,
          "SELECT id, wsum2(val) OVER (ORDER BY id ROWS BETWEEN 1 PRECEDING AND 1 FOLLOWING) " ^
          "FROM scores WHERE grp = 'a' ORDER BY id")
        val () = check ("custom moving window UDF step/inverse/value",
          udfWinRes = ["1|20", "2|45", "3|65", "4|55"])

        (* Named WINDOW inheritance & cycle rejection *)
        val namedWinRes = queryStrings (db,
          "SELECT id, SUM(val) OVER w2 FROM scores WHERE grp = 'a' " ^
          "WINDOW w1 AS (PARTITION BY grp), w2 AS (w1 ORDER BY id ROWS 1 PRECEDING) ORDER BY id")
        val () = check ("named WINDOW inheritance",
          namedWinRes = ["1|10", "2|20", "3|35", "4|55"])
        val () = check ("named WINDOW cycle raises SqliteError",
          raisesSqliteError (db, "SELECT SUM(val) OVER w1 FROM scores WINDOW w1 AS (w2), w2 AS (w1)"))
      in
        ()
      end)

  fun testRecursiveCtesAndCompounds () =
    Sqlite.withMemory (fn db =>
      let
        (* Fibonacci recursive CTE *)
        val fibRes = queryStrings (db,
          "WITH RECURSIVE fib(n, a, b) AS (" ^
          "  SELECT 0, 0, 1 UNION ALL " ^
          "  SELECT n + 1, b, a + b FROM fib WHERE n < 7" ^
          ") SELECT n, a FROM fib ORDER BY n")
        val () = check ("Fibonacci recursive CTE",
          fibRes = ["0|0", "1|1", "2|1", "3|2", "4|3", "5|5", "6|8", "7|13"])

        (* Cyclic directed graph transitive closure via UNION *)
        val () = Sqlite.exec (db,
          "CREATE TABLE edge(src INT, dst INT); " ^
          "INSERT INTO edge VALUES (1,2), (2,3), (3,1), (3,4);")
        val reachRes = queryStrings (db,
          "WITH RECURSIVE reach(x) AS (" ^
          "  SELECT 1 UNION " ^
          "  SELECT edge.dst FROM reach JOIN edge ON reach.x = edge.src" ^
          ") SELECT x FROM reach ORDER BY x")
        val () = check ("cyclic graph UNION recursive CTE terminates with all nodes",
          reachRes = ["1", "2", "3", "4"])

        (* MATERIALIZED vs NOT MATERIALIZED *)
        val matRes = queryStrings (db,
          "WITH m AS MATERIALIZED (SELECT 10 AS v), n AS NOT MATERIALIZED (SELECT v + 5 AS w FROM m) " ^
          "SELECT w FROM n")
        val () = check ("MATERIALIZED and NOT MATERIALIZED CTEs", matRes = ["15"])

        (* Disallowed recursive CTE constructs *)
        val () = check ("rejects aggregate in recursive term",
          raisesSqliteError (db, "WITH RECURSIVE r(x) AS (SELECT 1 UNION ALL SELECT MAX(x) + 1 FROM r) SELECT * FROM r"))
        val () = check ("rejects GROUP BY in recursive term",
          raisesSqliteError (db, "WITH RECURSIVE r(x) AS (SELECT 1 UNION ALL SELECT x + 1 FROM r GROUP BY x) SELECT * FROM r"))
        val () = check ("rejects window OVER in recursive term",
          raisesSqliteError (db, "WITH RECURSIVE r(x) AS (SELECT 1 UNION ALL SELECT ROW_NUMBER() OVER () FROM r) SELECT * FROM r"))
        val () = check ("rejects multiple self-references in recursive term",
          raisesSqliteError (db, "WITH RECURSIVE r(x) AS (SELECT 1 UNION ALL SELECT a.x FROM r a, r b) SELECT * FROM r"))

        (* Compound left-to-right precedence: (A UNION ALL B) INTERSECT C EXCEPT D *)
        val compRes = queryStrings (db,
          "SELECT 1 AS x UNION ALL SELECT 2 INTERSECT SELECT 2 EXCEPT SELECT 3 ORDER BY 1 DESC LIMIT 5")
        val () = check ("compound left-to-right precedence", compRes = ["2"])

        (* Correlated subqueries across SELECT / WHERE / HAVING / ORDER BY + NULLS FIRST/LAST *)
        val () = Sqlite.exec (db,
          "CREATE TABLE dept(id INT, name TEXT); CREATE TABLE emp(did INT, sal INT); " ^
          "INSERT INTO dept VALUES (1,'eng'), (2,'ops'), (3,'empty'); " ^
          "INSERT INTO emp VALUES (1,100), (1,200), (2,50);")
        val corrRes = queryStrings (db,
          "SELECT d.id, (SELECT MAX(e.sal) FROM emp e WHERE e.did = d.id) AS top_sal " ^
          "FROM dept d " ^
          "WHERE EXISTS (SELECT 1 FROM emp e WHERE e.did = d.id) OR d.id = 3 " ^
          "GROUP BY d.id HAVING d.id = 3 OR SUM(d.id) <= (SELECT COUNT(*) FROM emp e WHERE e.did = d.id) " ^
          "ORDER BY top_sal DESC NULLS FIRST")
        val () = check ("correlated SELECT/WHERE/HAVING/ORDER BY + NULLS FIRST",
          corrRes = ["3|NULL", "1|200"])
        val nullsLastRes = queryStrings (db,
          "SELECT d.id, (SELECT MAX(e.sal) FROM emp e WHERE e.did = d.id) AS top_sal " ^
          "FROM dept d ORDER BY top_sal ASC NULLS LAST")
        val () = check ("ORDER BY ASC NULLS LAST",
          nullsLastRes = ["2|50", "1|200", "3|NULL"])
      in
        ()
      end)

  fun testValueAndPlanContracts () =
    let
      val _ = (SqlitePlan.explainQueryPlan, SqlitePlan.explainSteps, SqlitePlan.prettyPlan,
               SqlitePlan.columnNames, SqlitePlan.paramCount, SqlitePlan.paramIndex,
               SqlitePlan.isReadOnly, SqlitePlan.step, SqlitePlan.reset, SqlitePlan.close)
      val c1 = SqliteValue.compare (SqliteValue.Int 10, SqliteValue.Real 10.0)
      val c2 = SqliteValue.compare (SqliteValue.Null, SqliteValue.Real ~1e30)
      val sumOverflow = SqliteValue.add
        (SqliteValue.Int (Option.valOf Int64.maxInt), SqliteValue.Int 1)
    in
      check ("Int 10 == Real 10.0 for RANGE", c1 = EQUAL);
      check ("Null < Real -1e30", c2 = LESS);
      check ("Int64 overflow promotes to Real",
        SqliteValue.storageClass sumOverflow = SqliteValue.RealClass)
    end

  val tests =
    Test.describe "sqlite-window-cte-public"
      [Test.it "window-ast-frames" testWindowAstAndFrames,
       Test.it "window-execution-and-frames" testWindowExecutionAndFrames,
       Test.it "recursive-ctes-and-compounds" testRecursiveCtesAndCompounds,
       Test.it "value-and-plan-contracts" testValueAndPlanContracts]
end

structure SqliteWindowCteMain =
  Main (struct val name = "sqlite-window-cte-public" val tests = SqliteWindowCteTest.tests end)
val () = SqliteWindowCteMain.main ()
