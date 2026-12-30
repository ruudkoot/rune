(* libraries: test/unit sqlite *)
(* End-to-end tests for lib/sqlite M14: idiomatic top-level Sqlite API,
   RAII exception safety, URI openWith, parameter binding, typed row decoders,
   O(1) fold streaming, scalar/aggregate/window UDFs, collations, authorizer,
   hooks, limits, full SQL feature integration, and stepped online SqliteBackup
   under concurrent writes. *)
structure SqliteApiTest =
struct
  val check = Expect.that

  fun cleanupFiles (dbPath : string) : unit =
    List.app (fn suf =>
      let val p = dbPath ^ suf
      in OS.FileSys.remove p handle OS.SysErr _ => ()
      end) ["", "-journal", "-wal", "-shm"]

  fun tmpDbPath (tag : string) : string =
    let
      val base = OS.FileSys.tmpName ()
      val () = OS.FileSys.remove base handle OS.SysErr _ => ()
    in
      base ^ "_" ^ tag ^ ".db"
    end

  fun expectSqliteErr (label : string, wantCode : Sqlite.error_code, f : unit -> unit) : unit =
    let
      val got =
        (f (); NONE)
        handle Sqlite.SqliteError info => SOME (#code info)
    in
      check (label, got = SOME wantCode)
    end

  fun testRaiiAndConnectionLifecycle () =
    let
      val dbPath = tmpDbPath "raii"
      val () = cleanupFiles dbPath

      (* 1. withDb exception safety: closes DB and releases locks *)
      val caughtDbEx =
        (Sqlite.withDb dbPath (fn db =>
           (Sqlite.exec (db, "CREATE TABLE t(id INTEGER PRIMARY KEY, v TEXT)");
            Sqlite.exec (db, "INSERT INTO t VALUES (1, 'ok')");
            raise Fail "boom"));
         false)
        handle Fail "boom" => true
      val () = check ("withDb re-raised user exception", caughtDbEx)

      (* Immediately open again and write -> lock was not leaked *)
      val () = Sqlite.withDb dbPath (fn db =>
        (Sqlite.exec (db, "INSERT INTO t VALUES (2, 'after')");
         check ("persisted row 1 and 2",
           List.length (Sqlite.query (db, "SELECT id FROM t ORDER BY id", [])) = 2)))

      (* 2. withTransaction & withSavepoint exception safety *)
      val () = Sqlite.withDb dbPath (fn db =>
        let
          val caughtTx =
            (Sqlite.withTransaction db SqliteSql.TxImmediate (fn d =>
               (Sqlite.exec (d, "INSERT INTO t VALUES (3, 'rolled_back')");
                raise Fail "tx_abort"));
             false)
            handle Fail "tx_abort" => true
          val () = check ("withTransaction re-raised and rolled back",
            caughtTx andalso not (Sqlite.inTransaction db) andalso
            List.length (Sqlite.query (db, "SELECT id FROM t", [])) = 2)

          val () = Sqlite.withTransaction db SqliteSql.TxImmediate (fn d =>
            (Sqlite.exec (d, "INSERT INTO t VALUES (4, 'outer')");
             let
               val caughtSp =
                 (Sqlite.withSavepoint d "sp_fail" (fn d2 =>
                    (Sqlite.exec (d2, "INSERT INTO t VALUES (5, 'inner_fail')");
                     raise Fail "sp_abort"));
                  false)
                 handle Fail "sp_abort" => true
             in
               check ("withSavepoint rolled back inner savepoint", caughtSp)
             end;
             Sqlite.withSavepoint d "sp_ok" (fn d2 =>
               Sqlite.exec (d2, "INSERT INTO t VALUES (6, 'inner_ok')"))))

          val ids = List.map (fn r => Sqlite.colInt (r, 0))
            (Sqlite.query (db, "SELECT id FROM t ORDER BY id", []))
        in
          check ("nested savepoints preserved outer + inner_ok", ids = [1, 2, 4, 6])
        end)

      (* 3. withStmt exception safety: releases read lock so writer can commit *)
      val () = Sqlite.withDb dbPath (fn db1 =>
        let
          val caughtSt =
            (Sqlite.withStmt (db1, "SELECT id FROM t ORDER BY id") (fn st =>
               (ignore (Sqlite.step st);
                raise Fail "stmt_abort"));
             false)
            handle Fail "stmt_abort" => true
          val () = check ("withStmt re-raised and finalized", caughtSt)
          (* Writer on a second connection can commit without ErrBusy *)
          val () = Sqlite.withDb dbPath (fn db2 =>
            Sqlite.exec (db2, "INSERT INTO t VALUES (7, 'from_db2')"))
        in
          check ("db1 sees row written by db2",
            List.length (Sqlite.query (db1, "SELECT id FROM t", [])) = 5)
        end)

      (* 4. URI openWith modes and close idempotency *)
      val uriRo = "file:" ^ dbPath ^ "?mode=ro"
      val roOpts : Sqlite.open_options =
        {vfs = NONE, readOnly = false, create = true, uri = true, cachePages = NONE, busyTimeoutMs = NONE}
      val roDb = Sqlite.openWith (uriRo, roOpts)
      val () = check ("URI mode=ro can read",
        List.length (Sqlite.query (roDb, "SELECT id FROM t", [])) = 5)
      val () = expectSqliteErr ("URI mode=ro rejects writes with ErrReadOnly", Sqlite.ErrReadOnly, fn () =>
        Sqlite.exec (roDb, "INSERT INTO t VALUES (99, 'fail')"))
      val () = Sqlite.close roDb
      val () = Sqlite.close roDb (* idempotent *)
      val () = expectSqliteErr ("operations after close raise ErrMisuse", Sqlite.ErrMisuse, fn () =>
        Sqlite.exec (roDb, "SELECT 1"))

      val missingPath = tmpDbPath "missing"
      val () = cleanupFiles missingPath
      val () = expectSqliteErr ("create=false on missing file raises ErrCantOpen", Sqlite.ErrCantOpen, fn () =>
        ignore (Sqlite.openWith (missingPath,
          {vfs = NONE, readOnly = false, create = false, uri = false, cachePages = NONE, busyTimeoutMs = NONE})))

      val () = cleanupFiles dbPath
    in
      ()
    end

  fun testBindingsDecodersAndFold () =
    Sqlite.withMemory (fn db =>
      let
        val () = Sqlite.exec (db, "CREATE TABLE vals(id INTEGER PRIMARY KEY, n INT, r REAL, s TEXT, b BLOB)")
        val blob1 = Word8Vector.fromList [0w1, 0w2, 0w255]
        val () = Sqlite.withStmt (db,
          "INSERT INTO vals(id, n, r, s, b) VALUES (?1, ?2, :rval, @sval, $bval)") (fn st =>
          (Sqlite.bindInt (st, 1, 1);
           Sqlite.bindInt64 (st, 2, 9000000000);
           Sqlite.bindNamed (st, ":rval", SqliteValue.Real 3.5);
           Sqlite.bindNamed (st, "@sval", SqliteValue.Text "hello");
           Sqlite.bindNamed (st, "$bval", SqliteValue.Blob blob1);
           check ("stepAll insert returns []", List.null (Sqlite.stepAll st));
           Sqlite.reset st;
           Sqlite.bindInt (st, 1, 2);
           (* keep ?2, :rval, @sval, $bval across reset *)
           ignore (Sqlite.step st);
           Sqlite.clearBindings st;
           Sqlite.reset st;
           Sqlite.bindInt (st, 1, 3);
           Sqlite.bindNull (st, 2);
           Sqlite.bindReal (st, 3, 0.0 / 0.0); (* NaN -> Null *)
           Sqlite.bindText (st, 4, "world");
           Sqlite.bindBlob (st, 5, Word8Vector.fromList []);
           ignore (Sqlite.step st)))

        val () = check ("changes/totalChanges/lastInsertRowid",
          Sqlite.changes db = 1 andalso Sqlite.totalChanges db = 3 andalso Sqlite.lastInsertRowid db = 3)

        val () = Sqlite.withStmt (db, "SELECT id, n, r, s, b FROM vals ORDER BY id") (fn st =>
          let
            val () = check ("columnCount and columnName",
              Sqlite.columnCount st = 5 andalso
              Sqlite.columnName (st, 0) = "id" andalso
              Sqlite.columnName (st, 4) = "b")
            val r1 = Option.valOf (Sqlite.step st)
            val r2 = Option.valOf (Sqlite.step st)
            val r3 = Option.valOf (Sqlite.step st)
            val r4 = Sqlite.step st
          in
            check ("r4 is NONE", not (Option.isSome r4));
            check ("r1 decoders",
              Sqlite.colInt (r1, 0) = 1 andalso
              Sqlite.colInt64 (r1, 1) = 9000000000 andalso
              Real.== (Sqlite.colReal (r1, 2), 3.5) andalso
              Sqlite.colText (r1, 3) = "hello" andalso
              Sqlite.colBlob (r1, 4) = blob1 andalso
              SqliteValue.compare (Sqlite.colByName (r1, "S"), SqliteValue.Text "hello") = EQUAL);
            check ("r2 kept bindings across reset", Sqlite.colText (r2, 3) = "hello");
            check ("r3 NaN became Null and colOpt works",
              Sqlite.colOpt Sqlite.colInt64 (r3, 1) = NONE andalso
              not (Option.isSome (Sqlite.colOpt Sqlite.colReal (r3, 2))) andalso
              Sqlite.colOpt Sqlite.colText (r3, 3) = SOME "world");
            expectSqliteErr ("colInt on Null raises ErrMismatch", Sqlite.ErrMismatch, fn () =>
              ignore (Sqlite.colInt (r3, 1)));
            (* Test int overflow when Int.maxInt < Int64.maxInt, or check large int64 on 64-bit *)
            ()
          end)

        (* Prepare error records sql and offset *)
        val errOk =
          (ignore (Sqlite.prepare (db, "SELECT FROM")); false)
          handle Sqlite.SqliteError {code = Sqlite.ErrError, sql = SOME s, offset = SOME off, ...} =>
            s = "SELECT FROM" andalso off >= 0
        val () = check ("prepare error includes sql and offset", errOk)

        (* Streaming fold over 2000 rows *)
        val () = Sqlite.withTransaction db SqliteSql.TxImmediate (fn _ =>
          Sqlite.withStmt (db, "INSERT INTO vals(n) VALUES (?)") (fn st =>
            let
              fun ins i =
                if i > 2000 then ()
                else (Sqlite.bindInt (st, 1, i); ignore (Sqlite.step st); Sqlite.reset st; ins (i + 1))
            in
              ins 1
            end))
        val sumN = Sqlite.withStmt (db, "SELECT n FROM vals WHERE n <= 2000") (fn st =>
          Sqlite.fold (fn (r, acc) => Int64.+ (acc, Sqlite.colInt64 (r, 0))) (0 : Int64.int) st)
        val () = check ("fold streamed 2000 rows with exact sum", sumN = 2001000)
      in
        ()
      end)

  fun testUdfsAndCollations () =
    Sqlite.withMemory (fn db =>
      let
        (* Custom scalar *)
        val () = Sqlite.createScalarFn (db, {name = "sq_add", arity = SOME 2, deterministic = true},
          fn [a, b] => SqliteValue.Int (Int64.+ (SqliteValue.toInt64 a, SqliteValue.toInt64 b))
           | _ => SqliteValue.Null)

        (* Custom aggregate: product *)
        val () = Sqlite.createAggregateFn (db, {name = "prod", arity = SOME 1, deterministic = true},
          fn () =>
            let
              val p = ref (1 : Int64.int)
              val any = ref false
            in
              {step = fn [v] =>
                 if SqliteValue.isNull v then ()
                 else (any := true; p := Int64.* (!p, SqliteValue.toInt64 v))
               | _ => (),
               final = fn () => if !any then SqliteValue.Int (!p) else SqliteValue.Null}
            end)

        (* Custom sliding window UDF with inverse *)
        val winInvCalls = ref 0
        val () = Sqlite.createWindowFn (db, {name = "win_sum", arity = SOME 1, deterministic = true},
          fn () =>
            let val s = ref (0 : Int64.int)
            in
              {step = fn [v] => if SqliteValue.isNull v then () else s := Int64.+ (!s, SqliteValue.toInt64 v) | _ => (),
               inverse = fn [v] =>
                 (winInvCalls := !winInvCalls + 1;
                  if SqliteValue.isNull v then () else s := Int64.- (!s, SqliteValue.toInt64 v))
                 | _ => (),
               value = fn () => SqliteValue.Int (!s),
               final = fn () => SqliteValue.Int (!s)}
            end)

        (* Custom collation: length-then-lexicographical *)
        val () = Sqlite.createCollation (db, "LEN_COLL", fn (a, b) =>
          case Int.compare (String.size a, String.size b) of
            EQUAL => String.compare (a, b)
          | ord => ord)

        val () = Sqlite.exec (db, "CREATE TABLE nums(x INT, tag TEXT COLLATE LEN_COLL)")
        val () = Sqlite.exec (db, "INSERT INTO nums VALUES (2, 'bbb'), (3, 'a'), (4, 'cc'), (5, 'dddd')")

        val rScalar = Sqlite.queryOne (db, "SELECT sq_add(10, 32)", [])
        val () = check ("custom scalar fn",
          Option.map (fn r => Sqlite.colInt (r, 0)) rScalar = SOME 42)

        val rAgg = Sqlite.queryOne (db, "SELECT prod(x) FROM nums", [])
        val () = check ("custom aggregate fn prod",
          Option.map (fn r => Sqlite.colInt (r, 0)) rAgg = SOME 120)
        val rAggWin = Sqlite.queryOne (db, "SELECT prod(x) OVER () FROM nums LIMIT 1", [])
        val () = check ("custom aggregate fn prod over ()",
          Option.map (fn r => Sqlite.colInt (r, 0)) rAggWin = SOME 120)

        val winRows = Sqlite.query (db,
          "SELECT x, win_sum(x) OVER (ORDER BY x ROWS BETWEEN 1 PRECEDING AND 1 FOLLOWING) FROM nums ORDER BY x", [])
        val winVals = List.map (fn r => (Sqlite.colInt (r, 0), Sqlite.colInt (r, 1))) winRows
        val () = check ("custom window fn moving frame",
          winVals = [(2, 5), (3, 9), (4, 12), (5, 9)] andalso !winInvCalls > 0)

        val sortedTags = List.map (fn r => Sqlite.colText (r, 0))
          (Sqlite.query (db, "SELECT tag FROM nums ORDER BY tag COLLATE LEN_COLL", []))
        val () = check ("custom collation ordering",
          sortedTags = ["a", "cc", "bbb", "dddd"])
      in
        ()
      end)

  fun testGovernanceHooksAndLimits () =
    Sqlite.withMemory (fn db =>
      let
        val () = Sqlite.exec (db, "CREATE TABLE items(id INTEGER PRIMARY KEY, secret TEXT, pub TEXT)")
        val () = Sqlite.exec (db, "INSERT INTO items VALUES (1, 'topsecret', 'hello')")

        (* Trace & Update hooks *)
        val traces = ref []
        val updates = ref []
        val () = Sqlite.setTraceHook (db, SOME (fn s => traces := s :: !traces))
        val () = Sqlite.setUpdateHook (db, SOME (fn ev => updates := (#kind ev, #tableName ev, #rowid ev) :: !updates))
        val () = Sqlite.exec (db, "INSERT INTO items VALUES (2, 's2', 'p2')")
        val () = Sqlite.exec (db, "UPDATE items SET pub = 'p2b' WHERE id = 2")
        val () = Sqlite.exec (db, "DELETE FROM items WHERE id = 2")
        val () = check ("trace hook recorded SQL", not (List.null (!traces)))
        val () = check ("update hook recorded insert/update/delete",
          List.rev (!updates) =
          [(Sqlite.UpdateInsert, "items", 2),
           (Sqlite.UpdateUpdate, "items", 2),
           (Sqlite.UpdateDelete, "items", 2)])
        val () = Sqlite.setTraceHook (db, NONE)
        val () = Sqlite.setUpdateHook (db, NONE)

        (* Authorizer: AuthDeny & AuthIgnore *)
        val () = Sqlite.setAuthorizer (db, SOME (fn req =>
          case #action req of
            Sqlite.AuthDelete => Sqlite.AuthDeny
          | Sqlite.AuthRead =>
              if #arg2 req = SOME "secret" then Sqlite.AuthIgnore else Sqlite.AuthOk
          | _ => Sqlite.AuthOk))
        val () = expectSqliteErr ("authorizer AuthDeny blocks DELETE", Sqlite.ErrAuth, fn () =>
          Sqlite.exec (db, "DELETE FROM items WHERE id = 1"))
        val authRow = Option.valOf (Sqlite.queryOne (db, "SELECT id, secret, pub FROM items", []))
        val () = check ("authorizer AuthIgnore on column returns NULL",
          Sqlite.colInt (authRow, 0) = 1 andalso
          SqliteValue.isNull (Sqlite.colValue (authRow, 1)) andalso
          Sqlite.colText (authRow, 2) = "hello")
        val () = Sqlite.setAuthorizer (db, NONE)

        (* Progress handler & interrupt *)
        val ticks = ref 0
        val () = Sqlite.setProgressHandler (db, 5, SOME (fn () =>
          (ticks := !ticks + 1; !ticks >= 3)))
        val () = expectSqliteErr ("progress handler cancels query with ErrInterrupt", Sqlite.ErrInterrupt, fn () =>
          ignore (Sqlite.query (db,
            "WITH RECURSIVE r(n) AS (SELECT 1 UNION ALL SELECT n+1 FROM r) SELECT n FROM r", [])))
        val () = Sqlite.setProgressHandler (db, 0, NONE)

        val () = Sqlite.withStmt (db, "SELECT id FROM items") (fn st =>
          (Sqlite.interrupt db;
           expectSqliteErr ("interrupt aborts prepared stmt with ErrInterrupt", Sqlite.ErrInterrupt, fn () =>
             ignore (Sqlite.step st))))

        (* All 11 limit_kinds *)
        val allKinds =
          [Sqlite.LimitLength, Sqlite.LimitSqlLength, Sqlite.LimitColumn,
           Sqlite.LimitExprDepth, Sqlite.LimitCompoundSelect, Sqlite.LimitVdbeOp,
           Sqlite.LimitFunctionArg, Sqlite.LimitAttached, Sqlite.LimitLikePatternLength,
           Sqlite.LimitVariableNumber, Sqlite.LimitTriggerDepth]
        val () = check ("all 11 limits positive defaults",
          List.all (fn k => Sqlite.getLimit (db, k) > 0) allKinds)

        val prevLen = Sqlite.setLimit (db, Sqlite.LimitLength, 8)
        val () = check ("setLimit(~1) queries without modifying", Sqlite.setLimit (db, Sqlite.LimitLength, ~1) = 8)
        val () = expectSqliteErr ("LimitLength blocks big zeroblob", Sqlite.ErrTooBig, fn () =>
          ignore (Sqlite.query (db, "SELECT zeroblob(9)", [])))
        val () = expectSqliteErr ("LimitLength blocks ||", Sqlite.ErrTooBig, fn () =>
          ignore (Sqlite.query (db, "SELECT 'abcde' || 'fghij'", [])))
        val () = expectSqliteErr ("LimitLength blocks quote()", Sqlite.ErrTooBig, fn () =>
          ignore (Sqlite.query (db, "SELECT quote('abcdefg')", [])))
        val () = expectSqliteErr ("LimitLength blocks group_concat()", Sqlite.ErrTooBig, fn () =>
          ignore (Sqlite.query (db, "WITH t(x) AS (VALUES ('aaaaa'), ('bbbbb')) SELECT group_concat(x) FROM t", [])))
        val () = expectSqliteErr ("LimitLength blocks json_group_array()", Sqlite.ErrTooBig, fn () =>
          ignore (Sqlite.query (db, "WITH t(x) AS (VALUES ('aaaaa'), ('bbbbb')) SELECT json_group_array(x) FROM t", [])))
        val _ = Sqlite.setLimit (db, Sqlite.LimitLength, prevLen)

        val prevSql = Sqlite.setLimit (db, Sqlite.LimitSqlLength, 10)
        val () = expectSqliteErr ("LimitSqlLength blocks long SQL", Sqlite.ErrTooBig, fn () =>
          Sqlite.exec (db, "SELECT 123456789"))
        val _ = Sqlite.setLimit (db, Sqlite.LimitSqlLength, prevSql)

        val prevDepth = Sqlite.setLimit (db, Sqlite.LimitExprDepth, 5)
        val () = expectSqliteErr ("LimitExprDepth(5) blocks deep expr", Sqlite.ErrError, fn () =>
          ignore (Sqlite.query (db, "SELECT ((((((1 + 2) + 3) + 4) + 5) + 6) + 7)", [])))
        val _ = Sqlite.setLimit (db, Sqlite.LimitExprDepth, 1200)
        val deep1050 =
          let
            fun mk 0 acc = acc
              | mk n acc = mk (n - 1) ("(" ^ acc ^ ")")
          in
            "SELECT " ^ mk 1050 "42"
          end
        val () = check ("LimitExprDepth(1200) accepts depth 1050",
          Option.map (fn r => Sqlite.colInt (r, 0)) (Sqlite.queryOne (db, deep1050, [])) = SOME 42)
        val _ = Sqlite.setLimit (db, Sqlite.LimitExprDepth, prevDepth)

        val prevLike = Sqlite.setLimit (db, Sqlite.LimitLikePatternLength, 4)
        val () = expectSqliteErr ("LimitLikePatternLength blocks LIKE op", Sqlite.ErrTooBig, fn () =>
          ignore (Sqlite.query (db, "SELECT 'abcdef' LIKE 'abcdef'", [])))
        val () = expectSqliteErr ("LimitLikePatternLength blocks like()", Sqlite.ErrTooBig, fn () =>
          ignore (Sqlite.query (db, "SELECT like('abcdef', 'abcdef')", [])))
        val _ = Sqlite.setLimit (db, Sqlite.LimitLikePatternLength, prevLike)

        val () = Sqlite.exec (db, "CREATE TABLE lc(a INT, b INT)")
        val prevCol = Sqlite.setLimit (db, Sqlite.LimitColumn, 2)
        val () = expectSqliteErr ("LimitColumn blocks ALTER TABLE ADD COLUMN", Sqlite.ErrTooBig, fn () =>
          Sqlite.exec (db, "ALTER TABLE lc ADD COLUMN c INT"))
        val () = expectSqliteErr ("LimitColumn blocks CREATE INDEX > maxCol", Sqlite.ErrTooBig, fn () =>
          Sqlite.exec (db, "CREATE INDEX idx_lc ON lc(a, b, a)"))
        val () = expectSqliteErr ("LimitColumn blocks GROUP BY > maxCol", Sqlite.ErrTooBig, fn () =>
          ignore (Sqlite.query (db, "SELECT 1 FROM lc GROUP BY a, b, 1", [])))
        val () = expectSqliteErr ("LimitColumn blocks ORDER BY > maxCol", Sqlite.ErrTooBig, fn () =>
          ignore (Sqlite.query (db, "SELECT 1 FROM lc ORDER BY a, b, 1", [])))
        val _ = Sqlite.setLimit (db, Sqlite.LimitColumn, prevCol)

        val prevComp = Sqlite.setLimit (db, Sqlite.LimitCompoundSelect, 2)
        val () = expectSqliteErr ("LimitCompoundSelect blocks 3-way UNION", Sqlite.ErrError, fn () =>
          ignore (Sqlite.query (db, "SELECT 1 UNION ALL SELECT 2 UNION ALL SELECT 3", [])))
        val _ = Sqlite.setLimit (db, Sqlite.LimitCompoundSelect, prevComp)

        val prevArg = Sqlite.setLimit (db, Sqlite.LimitFunctionArg, 2)
        val () = expectSqliteErr ("LimitFunctionArg blocks 3 args", Sqlite.ErrTooBig, fn () =>
          ignore (Sqlite.query (db, "SELECT coalesce(1, 2, 3)", [])))
        val _ = Sqlite.setLimit (db, Sqlite.LimitFunctionArg, prevArg)

        val prevVar = Sqlite.setLimit (db, Sqlite.LimitVariableNumber, 2)
        val () = expectSqliteErr ("LimitVariableNumber blocks ?3", Sqlite.ErrError, fn () =>
          ignore (Sqlite.prepare (db, "SELECT ?1, ?2, ?3")))
        val _ = Sqlite.setLimit (db, Sqlite.LimitVariableNumber, prevVar)

        val prevAtt = Sqlite.setLimit (db, Sqlite.LimitAttached, 1)
        val () = Sqlite.exec (db, "ATTACH ':memory:' AS a1")
        val () = expectSqliteErr ("LimitAttached blocks 2nd ATTACH", Sqlite.ErrError, fn () =>
          Sqlite.exec (db, "ATTACH ':memory:' AS a2"))
        val () = Sqlite.exec (db, "DETACH a1")
        val _ = Sqlite.setLimit (db, Sqlite.LimitAttached, prevAtt)
      in
        ()
      end)

  fun testEndToEndSqlIntegration () =
    Sqlite.withMemory (fn db =>
      let
        val () = Sqlite.exec (db,
          "PRAGMA foreign_keys = ON;" ^
          "CREATE TABLE dept(id INTEGER PRIMARY KEY, name TEXT NOT NULL UNIQUE);" ^
          "CREATE TABLE emp(id INTEGER PRIMARY KEY, did INT REFERENCES dept(id) ON DELETE CASCADE, " ^
          "  salary INT CHECK (salary >= 0), bonus INT GENERATED ALWAYS AS (salary / 10) VIRTUAL);" ^
          "CREATE INDEX idx_emp_did ON emp(did);" ^
          "CREATE TABLE audit(msg TEXT);" ^
          "CREATE TRIGGER tr_emp_ins AFTER INSERT ON emp BEGIN INSERT INTO audit VALUES ('emp:' || NEW.id); END;" ^
          "INSERT INTO dept VALUES (1, 'Eng'), (2, 'Sales');" ^
          "INSERT INTO emp(id, did, salary) VALUES (10, 1, 100), (20, 2, 200) " ^
          "  ON CONFLICT(id) DO UPDATE SET salary = excluded.salary;" ^
          "INSERT INTO emp(id, did, salary) VALUES (10, 1, 150) " ^
          "  ON CONFLICT(id) DO UPDATE SET salary = excluded.salary;")

        val retRows = Sqlite.query (db,
          "UPDATE emp SET salary = salary + 50 WHERE did = 1 RETURNING id, salary, bonus", [])
        val () = check ("UPDATE RETURNING and GENERATED VIRTUAL column",
          List.length retRows = 1 andalso
          Sqlite.colInt (List.hd retRows, 1) = 200 andalso
          Sqlite.colInt (List.hd retRows, 2) = 20)

        (* Window + Recursive CTE + JSON1 + Date/Time + Math *)
        val cteSum = Sqlite.colInt (Option.valOf (Sqlite.queryOne (db,
          "WITH RECURSIVE cnt(n) AS (SELECT 1 UNION ALL SELECT n+1 FROM cnt WHERE n < 5) " ^
          "SELECT sum(n) FROM cnt", [])), 0)
        val () = check ("recursive CTE sum 1..5 = 15", cteSum = 15)

        val mixedRow = Option.valOf (Sqlite.queryOne (db,
          "SELECT json_extract('{\"a\":[10,20]}', '$.a[1]'), date('2024-02-28', '+1 day'), round(sqrt(16))", []))
        val () = check ("JSON1 + DateTime + Math integration",
          Sqlite.colInt (mixedRow, 0) = 20 andalso
          Sqlite.colText (mixedRow, 1) = "2024-02-29" andalso
          Real.== (Sqlite.colReal (mixedRow, 2), 4.0))

        (* FK cascade & PRAGMA integrity_check & schema & explainQueryPlan *)
        val () = Sqlite.exec (db, "DELETE FROM dept WHERE id = 1")
        val () = check ("FK ON DELETE CASCADE removed emp in dept 1",
          Sqlite.colInt (Option.valOf (Sqlite.queryOne (db, "SELECT count(*) FROM emp", [])), 0) = 1)
        val () = check ("audit trigger fired",
          Sqlite.colInt (Option.valOf (Sqlite.queryOne (db, "SELECT count(*) FROM audit", [])), 0) = 2)
        val () = check ("schema reflects tables and indexes",
          Option.isSome (SqliteSchema.findTable (Sqlite.schema db, "emp")) andalso
          Option.isSome (SqliteSchema.findIndex (Sqlite.schema db, "idx_emp_did")))
        val eqp = Sqlite.explainQueryPlan (db, "SELECT id FROM emp WHERE did = 1")
        val () = check ("explainQueryPlan returns steps", not (List.null eqp))
        val ic = Sqlite.colText (Option.valOf (Sqlite.queryOne (db, "PRAGMA integrity_check", [])), 0)
        val () = check ("PRAGMA integrity_check = ok", ic = "ok")
      in
        ()
      end)

  fun testOnlineBackupAndConcurrentRestart () =
    let
      val srcPath = tmpDbPath "bkp_src"
      val dstPath = tmpDbPath "bkp_dst"
      val () = cleanupFiles srcPath
      val () = cleanupFiles dstPath

      val () = Sqlite.withDb srcPath (fn db =>
        (Sqlite.exec (db, "CREATE TABLE kv(id INTEGER PRIMARY KEY, body TEXT)");
         Sqlite.withTransaction db SqliteSql.TxImmediate (fn _ =>
           let
             fun ins i =
               if i > 120 then ()
               else (Sqlite.execParams (db, "INSERT INTO kv VALUES (?, ?)",
                       [SqliteValue.Int (Int64.fromInt i),
                        SqliteValue.Text (String.implode (List.tabulate (180, fn _ => #"x")))]);
                     ins (i + 1))
           in
             ins 1
           end)))

      (* 1. Stepped backup using SqlitePager + SqliteBackup with concurrent write *)
      val dv = SqliteVfs.diskVfs ()
      val pCfg = fn p =>
        {vfs = dv, path = p, readOnly = false, create = true, pageSize = 4096,
         cachePages = 64, journalMode = SqlitePager.JournalDelete,
         synchronous = SqlitePager.SyncFull, lockingMode = SqlitePager.LockingNormal,
         walAutoCheckpoint = 1000, busyTimeoutMs = 2000}
      val srcPager = SqlitePager.openPager (pCfg srcPath)
      val dstPager = SqlitePager.openPager (pCfg dstPath)

      (* First test incomplete finish -> rolls back destination *)
      val () = SqlitePager.beginWrite dstPager
      val dstBt = SqliteBtree.openBtree dstPager
      val _ = SqliteBtree.createTable (dstBt, SqliteBtree.TableTree)
      val () = SqlitePager.commit dstPager

      val bIncomplete = SqliteBackup.init {dest = dstPager, src = srcPager}
      val st1 = SqliteBackup.step (bIncomplete, 1)
      val () = check ("step(1) returns More",
        case st1 of SqliteBackup.More {remaining, pageCount} => remaining > 0 andalso pageCount > 1 | _ => false)
      val () = SqliteBackup.finish bIncomplete (* incomplete -> rollback *)

      (* Test stepped backup with concurrent source modification via a second Sqlite.db *)
      val b = SqliteBackup.init {dest = dstPager, src = srcPager}
      val totalBefore = SqliteBackup.pageCount b
      val () = check ("initial pageCount > 2", totalBefore > 2)
      val _ = SqliteBackup.step (b, 2)
      val remMid = SqliteBackup.remaining b
      val () = check ("remaining decreased after step(2)", remMid < totalBefore)

      (* Concurrent modification on src from another connection *)
      val () = Sqlite.withDb srcPath (fn writerDb =>
        Sqlite.exec (writerDb, "INSERT INTO kv VALUES (999, 'concurrent_write')"))

      (* Next step detects fileChangeCounter change and restarts cleanly from page 1 *)
      val finalStatus = SqliteBackup.step (b, ~1)
      val () = check ("final step returns Done",
        case finalStatus of SqliteBackup.Done {pageCount} => pageCount >= totalBefore | _ => false)
      val () = check ("remaining is 0 when Done", SqliteBackup.remaining b = 0)
      val () = SqliteBackup.finish b
      val () = SqlitePager.closePager srcPager
      val () = SqlitePager.closePager dstPager

      val () = Sqlite.withDb dstPath (fn dstDb =>
        (check ("dest integrity_check = ok",
           Sqlite.colText (Option.valOf (Sqlite.queryOne (dstDb, "PRAGMA integrity_check", [])), 0) = "ok");
         check ("dest contains concurrent write row 999",
           Sqlite.colText (Option.valOf (Sqlite.queryOne (dstDb, "SELECT body FROM kv WHERE id = 999", [])), 0) = "concurrent_write");
         check ("dest row count = 121",
           Sqlite.colInt (Option.valOf (Sqlite.queryOne (dstDb, "SELECT count(*) FROM kv", [])), 0) = 121)))

      (* 2. Sqlite.backupTo between :memory: and disk *)
      val memBackupPath = tmpDbPath "bkp_mem"
      val () = cleanupFiles memBackupPath
      val () = Sqlite.withMemory (fn memSrc =>
        (Sqlite.exec (memSrc, "CREATE TABLE m(k INT PRIMARY KEY, v TEXT)");
         Sqlite.exec (memSrc, "INSERT INTO m VALUES (1, 'mem1'), (2, 'mem2')");
         Sqlite.withDb memBackupPath (fn diskDst =>
           Sqlite.backupTo {src = memSrc, dest = diskDst, pagesPerStep = 1})))
      val () = Sqlite.withDb memBackupPath (fn diskCheck =>
        check ("backupTo :memory: -> disk preserved rows",
          List.length (Sqlite.query (diskCheck, "SELECT k FROM m ORDER BY k", [])) = 2))

      val () = cleanupFiles srcPath
      val () = cleanupFiles dstPath
      val () = cleanupFiles memBackupPath
    in
      ()
    end

  fun testGate2Regressions () =
    let
      val () = Sqlite.withMemory (fn db =>
        let
          (* JSON SUBTYPE propagation across json_array, json_quote, json_set, -> vs ->>, CASE/coalesce *)
          val jArr = Sqlite.colText (Option.valOf (Sqlite.queryOne (db,
            "SELECT json_array(1, json('[2,3]'))", [])), 0)
          val () = check ("json_array preserves json() subtype", jArr = "[1,[2,3]]")

          val jQuote = Sqlite.colText (Option.valOf (Sqlite.queryOne (db,
            "SELECT json_quote(json('[1,2]'))", [])), 0)
          val () = check ("json_quote preserves json() subtype", jQuote = "[1,2]")

          val jSet = Sqlite.colText (Option.valOf (Sqlite.queryOne (db,
            "SELECT json_set('{\"a\":1}', '$.b', json('[2,3]'))", [])), 0)
          val () = check ("json_set preserves json() subtype", jSet = "{\"a\":1,\"b\":[2,3]}")

          val jArrow = Sqlite.colText (Option.valOf (Sqlite.queryOne (db,
            "SELECT json_array('{\"a\":[1]}' -> 'a', '{\"a\":[1]}' ->> 'a')", [])), 0)
          val () = check ("-> preserves JSON subtype while ->> extracts plain text", jArrow = "[[1],\"[1]\"]")

          val jCaseCoal = Sqlite.colText (Option.valOf (Sqlite.queryOne (db,
            "SELECT json_array(CASE WHEN 1=1 THEN json('[1,2]') END, coalesce(NULL, json('{\"k\":3}')))", [])), 0)
          val () = check ("CASE and coalesce propagate JSON subtype", jCaseCoal = "[[1,2],{\"k\":3}]")

          val () = Sqlite.exec (db, "CREATE TABLE jwin(k TEXT, v TEXT); INSERT INTO jwin VALUES ('a', '[1,2]'), ('b', 'plain')")
          val jWinArr = Sqlite.colText (Option.valOf (Sqlite.queryOne (db,
            "SELECT json_group_array(CASE WHEN k = 'a' THEN json(v) ELSE v END) OVER () FROM jwin LIMIT 1", [])), 0)
          val () = check ("window json_group_array preserves JSON subtype", jWinArr = "[[1,2],\"plain\"]")
          val jWinObj = Sqlite.colText (Option.valOf (Sqlite.queryOne (db,
            "SELECT json_group_object(k, CASE WHEN k = 'a' THEN json(v) ELSE v END) OVER () FROM jwin LIMIT 1", [])), 0)
          val () = check ("window json_group_object preserves JSON subtype", jWinObj = "{\"a\":[1,2],\"b\":\"plain\"}")

          (* FTS5 weighted bm25(ft, w0, w1) *)
          val () = Sqlite.exec (db, "CREATE VIRTUAL TABLE ft_w USING fts5(title, body)")
          val () = Sqlite.exec (db,
            "INSERT INTO ft_w(rowid, title, body) VALUES " ^
            "(1, 'alpha', 'noise'), (2, 'noise', 'alpha alpha')")
          val wRows = Sqlite.query (db,
            "SELECT rowid, bm25(ft_w, 10.0, 1.0) FROM ft_w WHERE ft_w MATCH 'alpha' ORDER BY rowid", [])
          val () = check ("weighted bm25 favors higher-weight title match",
            case wRows of
              [r1, r2] => Real.< (Sqlite.colReal (r1, 1), Sqlite.colReal (r2, 1))
            | _ => false)

          (* ATTACH ? AS aux with bound parameter *)
          val () = Sqlite.execParams (db, "ATTACH ? AS aux", [SqliteValue.Text ":memory:"])
          val () = Sqlite.exec (db, "CREATE TABLE aux.t(x INT); INSERT INTO aux.t VALUES (77)")
          val () = check ("ATTACH ? AS aux queries attached table",
            Option.map (fn r => Sqlite.colInt (r, 0)) (Sqlite.queryOne (db, "SELECT x FROM aux.t", [])) = SOME 77)
          val () = Sqlite.exec (db, "DETACH aux")

          (* ROLLBACK outside transaction raises ErrError *)
          val () = expectSqliteErr ("ROLLBACK outside tx raises ErrError", Sqlite.ErrError, fn () =>
            Sqlite.exec (db, "ROLLBACK"))

          (* explainQueryPlan wraps parse & planner errors into SqliteError *)
          val () = expectSqliteErr ("explainQueryPlan wraps parse error", Sqlite.ErrError, fn () =>
            ignore (Sqlite.explainQueryPlan (db, "SELECT FROM")))
          val () = expectSqliteErr ("explainQueryPlan wraps missing table", Sqlite.ErrError, fn () =>
            ignore (Sqlite.explainQueryPlan (db, "SELECT * FROM no_such_tbl_xyz")))

          (* authorizeAndRewrite full AST coverage: RETURNING, SET, CTAS, CREATE VIEW *)
          val () = Sqlite.exec (db, "CREATE TABLE sec_t(id INT, secret TEXT, pub TEXT)")
          val () = Sqlite.setAuthorizer (db, SOME (fn req =>
            case (#action req, #arg2 req) of
              (Sqlite.AuthRead, SOME "secret") => Sqlite.AuthIgnore
            | _ => Sqlite.AuthOk))
          val retIns = Option.valOf (Sqlite.queryOne (db,
            "INSERT INTO sec_t(id, secret, pub) VALUES (1, 'top', 'ok') RETURNING id, secret", []))
          val () = check ("authorizeAndRewrite AuthIgnore on INSERT RETURNING",
            Sqlite.colInt (retIns, 0) = 1 andalso SqliteValue.isNull (Sqlite.colValue (retIns, 1)))
          val retUpd = Option.valOf (Sqlite.queryOne (db,
            "UPDATE sec_t SET pub = secret WHERE id = 1 RETURNING pub", []))
          val () = check ("authorizeAndRewrite AuthIgnore on UPDATE SET + RETURNING",
            SqliteValue.isNull (Sqlite.colValue (retUpd, 0)))
          val () = Sqlite.exec (db, "CREATE TABLE ct_sec AS SELECT id, secret FROM sec_t")
          val ctRow = Option.valOf (Sqlite.queryOne (db, "SELECT id, secret FROM ct_sec", []))
          val () = check ("authorizeAndRewrite AuthIgnore preserved in CTAS",
            Sqlite.colInt (ctRow, 0) = 1 andalso SqliteValue.isNull (Sqlite.colValue (ctRow, 1)))
          val () = Sqlite.exec (db, "CREATE VIEW cv_sec AS SELECT id, secret FROM sec_t")
          val cvRow = Option.valOf (Sqlite.queryOne (db, "SELECT id, secret FROM cv_sec", []))
          val () = check ("authorizeAndRewrite AuthIgnore preserved in CREATE VIEW",
            Sqlite.colInt (cvRow, 0) = 1 andalso SqliteValue.isNull (Sqlite.colValue (cvRow, 1)))
          val () = Sqlite.setAuthorizer (db, NONE)
        in
          ()
        end)

      (* Disk DB tests: VACUUM INTO ? on RO DB + target exists error, PRAGMA page_size=65536 WAL, late vtab hooks *)
      val pMain = tmpDbPath "g2_main"
      val pVac = tmpDbPath "g2_vac"
      val pWal = tmpDbPath "g2_wal"
      val () = cleanupFiles pMain
      val () = cleanupFiles pVac
      val () = cleanupFiles pWal

      val () = Sqlite.withDb pMain (fn db =>
        (Sqlite.exec (db, "CREATE TABLE kv(id INT PRIMARY KEY, v TEXT)");
         Sqlite.exec (db, "INSERT INTO kv VALUES (1, 'one'), (2, 'two')");
         Sqlite.exec (db, "CREATE VIRTUAL TABLE rt USING rtree(id, minX, maxX, minY, maxY)");
         Sqlite.exec (db, "INSERT INTO rt VALUES (10, 0.0, 5.0, 0.0, 5.0), (20, 50.0, 60.0, 50.0, 60.0)");
         Sqlite.exec (db, "CREATE VIRTUAL TABLE ft USING fts5(x)");
         Sqlite.exec (db, "INSERT INTO ft(rowid, x) VALUES (1, 'hello world')")))

      (* Read-only VACUUM INTO ? *)
      val roOpts : Sqlite.open_options =
        {vfs = NONE, readOnly = true, create = false, uri = false, cachePages = NONE, busyTimeoutMs = NONE}
      val roDb = Sqlite.openWith (pMain, roOpts)
      val () = Sqlite.execParams (roDb, "VACUUM INTO ?", [SqliteValue.Text pVac])
      val () = expectSqliteErr ("VACUUM INTO existing file fails", Sqlite.ErrError, fn () =>
        Sqlite.execParams (roDb, "VACUUM INTO ?", [SqliteValue.Text pVac]))
      val () = Sqlite.close roDb
      val () = Sqlite.withDb pVac (fn vdb =>
        check ("VACUUM INTO ? from RO DB copied rows",
          List.length (Sqlite.query (vdb, "SELECT id FROM kv", [])) = 2))

      (* Late registerRtreeGeom and registerFts5Tokenizer on reopened DB *)
      val () = Sqlite.withDb pMain (fn db2 =>
        let
          val boxCb : SqliteRtree.geom_callback =
            fn (params, bbox) =>
              case (params, bbox) of
                ([vx1, vx2, vy1, vy2], [(bMinX, bMaxX), (bMinY, bMaxY)]) =>
                  let
                    val x1 = SqliteValue.toReal vx1
                    val x2 = SqliteValue.toReal vx2
                    val y1 = SqliteValue.toReal vy1
                    val y2 = SqliteValue.toReal vy2
                  in
                    if bMaxX >= x1 andalso bMinX <= x2 andalso bMaxY >= y1 andalso bMinY <= y2 then
                      SqliteRtree.PartlyWithin
                    else SqliteRtree.NotWithin
                  end
              | _ => SqliteRtree.NotWithin
          val () = Sqlite.registerRtreeGeom (db2, "boxcheck", boxCb)
          val rtIds = List.map (fn r => Sqlite.colInt (r, 0))
            (Sqlite.query (db2, "SELECT id FROM rt WHERE id MATCH 'boxcheck(0.0, 10.0, 0.0, 10.0)'", []))
          val () = check ("late registerRtreeGeom works on existing rtree table", rtIds = [10])

          val lateTok : SqliteFts5.tokenizer =
            SqliteFts5.asciiTokenizer {tokenChars = "", separators = ""}
          val lateTokNamed : SqliteFts5.tokenizer =
            {name = "late_tok", tokenize = #tokenize lateTok}
          val () = Sqlite.registerFts5Tokenizer (db2, lateTokNamed)
          val () = Sqlite.exec (db2, "CREATE VIRTUAL TABLE ft_late USING fts5(x, tokenize='late_tok')")
          val () = Sqlite.exec (db2, "INSERT INTO ft_late(rowid, x) VALUES (1, 'custom token')")
          val () = check ("late registerFts5Tokenizer works",
            List.length (Sqlite.query (db2, "SELECT rowid FROM ft_late WHERE ft_late MATCH 'custom'", [])) = 1)
        in
          ()
        end)

      (* PRAGMA page_size = 65536; PRAGMA journal_mode = WAL; page_count & freelist_count *)
      val () = Sqlite.withDb pWal (fn wdb =>
        (Sqlite.exec (wdb, "PRAGMA page_size = 65536; PRAGMA journal_mode = WAL;");
         Sqlite.exec (wdb, "CREATE TABLE t(a INT); INSERT INTO t VALUES (1);");
         check ("PRAGMA page_size = 65536 persisted",
           Option.map (fn r => Sqlite.colInt (r, 0)) (Sqlite.queryOne (wdb, "PRAGMA page_size", [])) = SOME 65536);
         check ("PRAGMA journal_mode = WAL persisted",
           Option.map (fn r => String.map Char.toLower (Sqlite.colText (r, 0)))
             (Sqlite.queryOne (wdb, "PRAGMA journal_mode", [])) = SOME "wal");
         check ("PRAGMA page_count & freelist_count return rows",
           Option.isSome (Sqlite.queryOne (wdb, "PRAGMA page_count", [])) andalso
           Option.isSome (Sqlite.queryOne (wdb, "PRAGMA freelist_count", [])))))

      val () = cleanupFiles pMain
      val () = cleanupFiles pVac
      val () = cleanupFiles pWal

      (* B55 wide-table DML/SELECT/INDEX/PRAGMA with 40 columns *)
      val () = Sqlite.withDb ":memory:" (fn wdb =>
        let
          val nC = 40
          val colDefs = String.concatWith ", " ("id INTEGER PRIMARY KEY" :: List.tabulate (nC - 1, fn i => "c" ^ Int.toString (i + 1) ^ " INT"))
          val valList = String.concatWith ", " ("1" :: List.tabulate (nC - 1, fn i => Int.toString (i + 2)))
          val () = Sqlite.exec (wdb, "CREATE TABLE wide(" ^ colDefs ^ "); CREATE INDEX idx_wide ON wide(c38, c39);")
          val () = Sqlite.exec (wdb, "INSERT INTO wide VALUES (" ^ valList ^ ");")
          val () = Sqlite.exec (wdb, "UPDATE wide SET c39 = c39 + 100 WHERE id = 1;")
          val got39 = Option.map (fn r => Sqlite.colInt (r, 0)) (Sqlite.queryOne (wdb, "SELECT c39 FROM wide WHERE c38 = 39", []))
          val fkNone = not (Option.isSome (Sqlite.queryOne (wdb, "PRAGMA foreign_key_list(wide)", [])))
        in
          check ("B55 wide 40-col DML/SELECT/INDEX", got39 = SOME 140 andalso fkNone)
        end)
    in
      ()
    end

  fun testAuditSliceCRegressions () =
    Sqlite.withMemory (fn db =>
      let
        (* 1. Transactional DDL rollback (BEGIN + SAVEPOINT) *)
        val () = Sqlite.exec (db, "BEGIN; CREATE TABLE tx_ddl(x INT); INSERT INTO tx_ddl VALUES (1); ROLLBACK;")
        val () = expectSqliteErr ("rolled-back CREATE TABLE does not exist", Sqlite.ErrError, fn () =>
          ignore (Sqlite.query (db, "SELECT * FROM tx_ddl", [])))
        val () = Sqlite.exec (db, "SAVEPOINT sp_ddl; CREATE TABLE sp_t(x INT); ROLLBACK TO sp_ddl; RELEASE sp_ddl;")
        val () = expectSqliteErr ("savepoint rolled-back CREATE TABLE does not exist", Sqlite.ErrError, fn () =>
          ignore (Sqlite.query (db, "SELECT * FROM sp_t", [])))

        (* 2. CREATE UNIQUE INDEX rejects existing duplicates *)
        val () = Sqlite.exec (db, "CREATE TABLE dup_t(id INT, v TEXT); INSERT INTO dup_t VALUES (1, 'a'), (2, 'a');")
        val () = expectSqliteErr ("CREATE UNIQUE INDEX fails on duplicate rows", Sqlite.ErrConstraint, fn () =>
          Sqlite.exec (db, "CREATE UNIQUE INDEX uq_dup ON dup_t(v)"))

        (* 3. CREATE TABLE/VIEW IF NOT EXISTS over existing INDEX fails *)
        val () = Sqlite.exec (db, "CREATE INDEX idx_clash ON dup_t(id)")
        val () = expectSqliteErr ("CREATE TABLE IF NOT EXISTS rejects index name clash", Sqlite.ErrError, fn () =>
          Sqlite.exec (db, "CREATE TABLE IF NOT EXISTS idx_clash(x INT)"))
        val () = expectSqliteErr ("CREATE VIEW IF NOT EXISTS rejects index name clash", Sqlite.ErrError, fn () =>
          Sqlite.exec (db, "CREATE VIEW IF NOT EXISTS idx_clash AS SELECT 1"))
        val () = Sqlite.exec (db, "CREATE TABLE IF NOT EXISTS dup_t(z INT)")

        (* 4. ALTER TABLE RENAME rewrites SELECT old.* in views, and RENAME COLUMN preserves unrelated OLD/NEW *)
        val () = Sqlite.exec (db, "CREATE TABLE r_src(a INT, b INT); INSERT INTO r_src VALUES (1, 2);")
        val () = Sqlite.exec (db, "CREATE VIEW v_star AS SELECT r_src.* FROM r_src;")
        val () = Sqlite.exec (db, "ALTER TABLE r_src RENAME TO r_dst;")
        val vRow = Option.valOf (Sqlite.queryOne (db, "SELECT a, b FROM v_star", []))
        val () = check ("ALTER TABLE RENAME rewrote view old.*",
          Sqlite.colInt (vRow, 0) = 1 andalso Sqlite.colInt (vRow, 1) = 2)

        val () = Sqlite.exec (db, "CREATE TABLE t_other(x INT); CREATE TABLE t_log(v INT);")
        val () = Sqlite.exec (db, "CREATE TRIGGER tr_other AFTER INSERT ON t_other BEGIN INSERT INTO t_log VALUES (NEW.x); END;")
        val () = Sqlite.exec (db, "CREATE TABLE t_ren(x INT);")
        val () = Sqlite.exec (db, "ALTER TABLE t_ren RENAME COLUMN x TO y;")
        val () = Sqlite.exec (db, "INSERT INTO t_other VALUES (55);")
        val () = check ("RENAME COLUMN on t_ren did not corrupt NEW.x on t_other trigger",
          Option.map (fn r => Sqlite.colInt (r, 0)) (Sqlite.queryOne (db, "SELECT v FROM t_log", [])) = SOME 55)

        (* 5. WITHOUT ROWID DROP COLUMN with NOCASE PK collation *)
        val () = Sqlite.exec (db, "CREATE TABLE wr_nc(k TEXT COLLATE NOCASE PRIMARY KEY, dropme INT, keep INT) WITHOUT ROWID;")
        val () = Sqlite.exec (db, "INSERT INTO wr_nc VALUES ('AbC', 1, 10), ('def', 2, 20);")
        val () = Sqlite.exec (db, "ALTER TABLE wr_nc DROP COLUMN dropme;")
        val wrGot = Option.map (fn r => Sqlite.colInt (r, 0))
          (Sqlite.queryOne (db, "SELECT keep FROM wr_nc WHERE k = 'abc'", []))
        val () = check ("WITHOUT ROWID NOCASE PK intact after DROP COLUMN", wrGot = SOME 10)

        (* 6. Authorizer SELECT * and SELECT t.* enforcement (AuthDeny and AuthIgnore) *)
        val () = Sqlite.exec (db, "CREATE TABLE auth_star(pub INT, sec TEXT); INSERT INTO auth_star VALUES (7, 'hidden');")
        val () = Sqlite.setAuthorizer (db, SOME (fn req =>
          case (#action req, #arg2 req) of
            (Sqlite.AuthRead, SOME "sec") => Sqlite.AuthDeny
          | _ => Sqlite.AuthOk))
        val () = expectSqliteErr ("SELECT * blocked when AuthDeny on column", Sqlite.ErrAuth, fn () =>
          ignore (Sqlite.query (db, "SELECT * FROM auth_star", [])))
        val () = expectSqliteErr ("SELECT t.* blocked when AuthDeny on column", Sqlite.ErrAuth, fn () =>
          ignore (Sqlite.query (db, "SELECT a.* FROM auth_star a", [])))
        val () = Sqlite.setAuthorizer (db, SOME (fn req =>
          case (#action req, #arg2 req) of
            (Sqlite.AuthRead, SOME "sec") => Sqlite.AuthIgnore
          | _ => Sqlite.AuthOk))
        val sRow1 = Option.valOf (Sqlite.queryOne (db, "SELECT * FROM auth_star", []))
        val sRow2 = Option.valOf (Sqlite.queryOne (db, "SELECT a.* FROM auth_star a", []))
        val () = check ("SELECT * AuthIgnore nullifies restricted column",
          Sqlite.colInt (sRow1, 0) = 7 andalso SqliteValue.isNull (Sqlite.colValue (sRow1, 1)))
        val () = check ("SELECT t.* AuthIgnore nullifies restricted column",
          Sqlite.colInt (sRow2, 0) = 7 andalso SqliteValue.isNull (Sqlite.colValue (sRow2, 1)))
        val () = Sqlite.setAuthorizer (db, NONE)

        (* 7. Parameterized CREATE TABLE AS SELECT ? *)
        val () = Sqlite.execParams (db, "CREATE TABLE ctas_p AS SELECT ? AS a, ? AS b",
          [SqliteValue.Int 42, SqliteValue.Text "ok"])
        val cpRow = Option.valOf (Sqlite.queryOne (db, "SELECT a, b FROM ctas_p", []))
        val () = check ("CREATE TABLE AS SELECT with bound params",
          Sqlite.colInt (cpRow, 0) = 42 andalso Sqlite.colText (cpRow, 1) = "ok")

        (* 8. LIMIT / OFFSET datatype validation and TopN large LIMIT *)
        val () = Sqlite.exec (db, "CREATE TABLE lim_t(id INTEGER PRIMARY KEY, v INT); INSERT INTO lim_t VALUES (-2, 1), (-1, 2), (1, 3), (2, 4);")
        val () = expectSqliteErr ("LIMIT NULL raises ErrMismatch", Sqlite.ErrMismatch, fn () =>
          ignore (Sqlite.query (db, "SELECT id FROM lim_t LIMIT NULL", [])))
        val () = expectSqliteErr ("LIMIT 1.5 raises ErrMismatch", Sqlite.ErrMismatch, fn () =>
          ignore (Sqlite.query (db, "SELECT id FROM lim_t LIMIT 1.5", [])))
        val () = expectSqliteErr ("LIMIT 'abc' raises ErrMismatch", Sqlite.ErrMismatch, fn () =>
          ignore (Sqlite.query (db, "SELECT id FROM lim_t LIMIT 'abc'", [])))
        val limFloat = List.map (fn r => Sqlite.colInt (r, 0))
          (Sqlite.query (db, "SELECT id FROM lim_t ORDER BY id LIMIT 2.0", []))
        val () = check ("LIMIT 2.0 accepted", limFloat = [~2, ~1])
        val limHuge = List.map (fn r => Sqlite.colInt (r, 0))
          (Sqlite.query (db, "SELECT id FROM lim_t ORDER BY v DESC LIMIT 99999999", []))
        val () = check ("TopN huge LIMIT returns all rows", limHuge = [2, 1, ~1, ~2])

        (* 9. RowidRangeSeek float and text bounds *)
        val rGe = List.map (fn r => Sqlite.colInt (r, 0))
          (Sqlite.query (db, "SELECT id FROM lim_t WHERE id >= 1.5 ORDER BY id", []))
        val rLeNeg = List.map (fn r => Sqlite.colInt (r, 0))
          (Sqlite.query (db, "SELECT id FROM lim_t WHERE id <= -1.5 ORDER BY id", []))
        val rLtPos = List.map (fn r => Sqlite.colInt (r, 0))
          (Sqlite.query (db, "SELECT id FROM lim_t WHERE id < 1.5 ORDER BY id DESC", []))
        val rLtTxt = List.map (fn r => Sqlite.colInt (r, 0))
          (Sqlite.query (db, "SELECT id FROM lim_t WHERE id < 'abc' ORDER BY id", []))
        val rGtTxt = List.map (fn r => Sqlite.colInt (r, 0))
          (Sqlite.query (db, "SELECT id FROM lim_t WHERE id > 'abc'", []))
        val () = check ("RowidRangeSeek >= 1.5 exact", rGe = [2])
        val () = check ("RowidRangeSeek <= -1.5 exact", rLeNeg = [~2])
        val () = check ("RowidRangeSeek < 1.5 DESC exact", rLtPos = [1, ~1, ~2])
        val () = check ("RowidRangeSeek < 'abc' returns all int rowids", rLtTxt = [~2, ~1, 1, 2])
        val () = check ("RowidRangeSeek > 'abc' returns empty", rGtTxt = [])

        (* 10. Custom collation in DISTINCT, UNION, INTERSECT, EXCEPT, HashJoin, GROUP BY, MIN/MAX *)
        val () = Sqlite.createCollation (db, "FOLD_FIRST", fn (a, b) =>
          let
            val fa = if String.size a = 0 then #"\000" else Char.toLower (String.sub (a, 0))
            val fb = if String.size b = 0 then #"\000" else Char.toLower (String.sub (b, 0))
          in
            Char.compare (fa, fb)
          end)
        val () = Sqlite.exec (db,
          "CREATE TABLE cc_a(k TEXT COLLATE FOLD_FIRST); " ^
          "CREATE TABLE cc_b(k TEXT COLLATE FOLD_FIRST); " ^
          "INSERT INTO cc_a VALUES ('apple'), ('Apricot'), ('banana'); " ^
          "INSERT INTO cc_b VALUES ('Ant'), ('cherry');")
        val distCnt = List.length (Sqlite.query (db, "SELECT DISTINCT k FROM cc_a", []))
        val unionCnt = List.length (Sqlite.query (db, "SELECT k FROM cc_a UNION SELECT k FROM cc_b", []))
        val interCnt = List.length (Sqlite.query (db, "SELECT k FROM cc_a INTERSECT SELECT k FROM cc_b", []))
        val excCnt = List.length (Sqlite.query (db, "SELECT k FROM cc_a EXCEPT SELECT k FROM cc_b", []))
        val joinCnt = List.length (Sqlite.query (db, "SELECT a.k, b.k FROM cc_a a JOIN cc_b b ON a.k = b.k", []))
        val cdCnt = Sqlite.colInt (Option.valOf (Sqlite.queryOne (db, "SELECT COUNT(DISTINCT k) FROM cc_a", [])), 0)
        val () = check ("custom collation DISTINCT = 2", distCnt = 2)
        val () = check ("custom collation UNION = 3", unionCnt = 3)
        val () = check ("custom collation INTERSECT = 1", interCnt = 1)
        val () = check ("custom collation EXCEPT = 1", excCnt = 1)
        val () = check ("custom collation JOIN = 2", joinCnt = 2)
        val () = check ("custom collation COUNT(DISTINCT) = 2", cdCnt = 2)

        (* 11. json_group_array(DISTINCT x) keeps NULL, and per-row group_concat separator *)
        val () = Sqlite.exec (db, "CREATE TABLE gc_t(id INT, v TEXT, sep TEXT);")
        val () = Sqlite.exec (db,
          "INSERT INTO gc_t VALUES (1, 'a', '-'), (2, 'b', '|'), (3, 'c', NULL), (4, 'd', '/');")
        val gcStr = Sqlite.colText (Option.valOf (Sqlite.queryOne (db, "SELECT group_concat(v, sep) FROM gc_t", [])), 0)
        val () = check ("group_concat uses per-row separator", gcStr = "a|bc/d")
        val jgaDist = Sqlite.colText (Option.valOf (Sqlite.queryOne (db,
          "SELECT json_group_array(DISTINCT x) FROM (SELECT 1 AS x UNION ALL SELECT NULL UNION ALL SELECT NULL UNION ALL SELECT 2)", [])), 0)
        val () = check ("json_group_array(DISTINCT x) preserves single null", jgaDist = "[1,null,2]")

        (* 12. Nested subquery depth limit enforcement *)
        val () = ignore (Sqlite.setLimit (db, Sqlite.LimitExprDepth, 15))
        fun nestSub 0 = "1"
          | nestSub n = "(SELECT " ^ nestSub (n - 1) ^ ")"
        val () = expectSqliteErr ("deeply nested scalar subqueries hit LimitExprDepth", Sqlite.ErrError, fn () =>
          ignore (Sqlite.query (db, "SELECT " ^ nestSub 20, [])))
      in
        ()
      end)

  val tests =
    Test.describe "sqlite-api"
      [Test.it "raii-and-connection-lifecycle" testRaiiAndConnectionLifecycle,
       Test.it "bindings-decoders-and-fold" testBindingsDecodersAndFold,
       Test.it "udfs-and-collations" testUdfsAndCollations,
       Test.it "governance-hooks-and-limits" testGovernanceHooksAndLimits,
       Test.it "end-to-end-sql-integration" testEndToEndSqlIntegration,
       Test.it "online-backup-and-concurrent-restart" testOnlineBackupAndConcurrentRestart,
       Test.it "gate2-regressions" testGate2Regressions,
       Test.it "audit-slice-c-regressions" testAuditSliceCRegressions]
end

structure SqliteApiMain = Main (struct val name = "sqlite-api" val tests = SqliteApiTest.tests end)
val () = SqliteApiMain.main ()
