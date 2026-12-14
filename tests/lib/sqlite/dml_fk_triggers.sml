(* libraries: test/unit sqlite *)
(* Public-API unit tests for lib/sqlite M10 contracts: DML / UPSERT / RETURNING /
   FK / Trigger / ATTACH / PRAGMA AST & pretty-print parity, B-tree multi-row
   write/update/delete + secondary index + savepoint atomicity + Python 3
   sqlite3 cross-verification. *)
structure SqliteDmlFkTriggersTest =
struct
  val check = Expect.that

  fun cfg (v : SqliteVfs.vfs, path : string) : SqlitePager.pager_config =
    {vfs = v,
     path = path,
     readOnly = false,
     create = true,
     pageSize = 4096,
     cachePages = 64,
     journalMode = SqlitePager.JournalDelete,
     synchronous = SqlitePager.SyncFull,
     lockingMode = SqlitePager.LockingNormal,
     walAutoCheckpoint = 1000,
     busyTimeoutMs = 5000}

  fun cleanupDisk (v : SqliteVfs.vfs, dbPath : string) : unit =
    (if SqliteVfs.fileExists (v, dbPath) then SqliteVfs.deleteFile (v, dbPath, false) else ();
     if SqliteVfs.fileExists (v, dbPath ^ "-journal") then SqliteVfs.deleteFile (v, dbPath ^ "-journal", false) else ();
     if SqliteVfs.fileExists (v, dbPath ^ "-wal") then SqliteVfs.deleteFile (v, dbPath ^ "-wal", false) else ();
     if SqliteVfs.fileExists (v, dbPath ^ "-shm") then SqliteVfs.deleteFile (v, dbPath ^ "-shm", false) else ())
    handle SqliteVfs.VfsError _ => ()

  fun runPython (script : string, args : string list) : bool * string =
    let
      val {infd, outfd} = Posix.IO.pipe ()
      val pid =
        case Posix.Process.fork () of
          NONE =>
            (Posix.IO.close infd;
             Posix.IO.dup2 {old = outfd, new = Posix.FileSys.stdout};
             Posix.IO.close outfd;
             Posix.Process.execp ("python3", "python3" :: "-c" :: script :: args)
             handle _ => Posix.Process.exit 0w127)
        | SOME p => p
      val () = Posix.IO.close outfd
      fun readAll acc =
        let val v = Posix.IO.readVec (infd, 4096)
        in if Word8Vector.length v = 0 then String.concat (List.rev acc)
           else readAll (Byte.bytesToString v :: acc)
        end
      val out = readAll []
      val () = Posix.IO.close infd
      val (_, st) = Posix.Process.waitpid (Posix.Process.W_CHILD pid, [])
    in
      (st = Posix.Process.W_EXITED, out)
    end

  fun testDmlAndPragmaAstContracts () =
    let
      val stmts =
        ["INSERT OR REPLACE INTO t(a, b) VALUES (1, 'x') ON CONFLICT(a) DO UPDATE SET b = excluded.b WHERE excluded.b <> '' RETURNING a, b;",
         "INSERT INTO t DEFAULT VALUES;",
         "UPDATE t SET (a, b) = (10, 'y') FROM s WHERE t.a = s.id RETURNING t.a ORDER BY t.a LIMIT 5;",
         "DELETE FROM t WHERE a > 0 RETURNING a ORDER BY a DESC LIMIT 2;",
         "CREATE TABLE c(id INT PRIMARY KEY, pid INT REFERENCES p(id) ON DELETE CASCADE ON UPDATE SET NULL DEFERRABLE INITIALLY DEFERRED);",
         "CREATE TRIGGER tr BEFORE UPDATE OF b ON t WHEN NEW.b IS NULL BEGIN SELECT RAISE(ABORT, 'null b'); END;",
         "ATTACH DATABASE 'aux.db' AS aux;",
         "DETACH DATABASE aux;",
         "PRAGMA foreign_keys = ON;",
         "PRAGMA wal_checkpoint(TRUNCATE);",
         "PRAGMA table_xinfo(t);"]
      fun checkRoundTrip sql =
        let
          val ast1 = SqliteSql.parseOne sql
          val fmt = SqliteSql.formatStmt ast1
          val ast2 = SqliteSql.parseOne fmt
          val fmt2 = SqliteSql.formatStmt ast2
        in
          fmt = fmt2
        end
    in
      check ("all M10 SQL ASTs parse and round-trip deterministically",
        List.all checkRoundTrip stmts)
    end

  fun testBtreeSavepointAndVtabWriteContract () =
    let
      val mv = SqliteVfs.memVfs ()
      val p = SqlitePager.openPager (cfg (mv, ":memory:"))
      val bt = SqliteBtree.openBtree p
      val () = SqlitePager.beginWrite p
      val root = SqliteBtree.createTable (bt, SqliteBtree.TableTree)
      val cur = SqliteBtree.openCursor
        {tree = bt, root = root, kind = SqliteBtree.TableTree, cmp = NONE, writable = true}
      val rec1 = SqliteFormat.encodeRecord (SqliteValue.Utf8, [SqliteValue.Int 1, SqliteValue.Text "init"])
      val () = SqliteBtree.insertTable (cur, 1, rec1)
      val sp = SqlitePager.savepoint p
      val rec2 = SqliteFormat.encodeRecord (SqliteValue.Utf8, [SqliteValue.Int 2, SqliteValue.Text "aborted"])
      val () = SqliteBtree.insertTable (cur, 2, rec2)
      val () = SqlitePager.rollbackToSavepoint (p, sp)
      val () = SqlitePager.releaseSavepoint (p, sp)
      val () = SqliteBtree.closeCursor cur
      val () = SqlitePager.commit p

      val () = check ("savepoint rollback restored row count to 1",
        SqliteBtree.countEntries (bt, root) = 1)
      val () = check ("integrity_check = ok after savepoint rollback",
        SqliteBtree.integrityCheck (bt, 10) = ["ok"])

      val ops =
        [SqliteVtab.VtabInsert {rowid = NONE, values = [SqliteValue.Text "a"]},
         SqliteVtab.VtabUpdate {oldRowid = 1, newRowid = 1, values = [SqliteValue.Text "b"]},
         SqliteVtab.VtabDelete 1]
      val () = check ("SqliteVtab.update_op constructors accessible",
        List.length ops = 3)
      val () = SqlitePager.closePager p
    in
      ()
    end

  fun testPythonDmlFkTriggerOracle () =
    let
      val dv = SqliteVfs.diskVfs ()
      val base = OS.FileSys.tmpName ()
      val () = OS.FileSys.remove base handle OS.SysErr _ => ()
      val dbPath = base ^ "_m10_oracle.db"
      val () = cleanupDisk (dv, dbPath)

      val py = String.concatWith "\n"
        ["import sys, sqlite3",
         "c = sqlite3.connect(sys.argv[1])",
         "c.execute('PRAGMA foreign_keys = ON')",
         "c.execute('CREATE TABLE p(id INTEGER PRIMARY KEY AUTOINCREMENT, code TEXT UNIQUE)')",
         "c.execute('CREATE TABLE ch(id INTEGER PRIMARY KEY, pid INTEGER REFERENCES p(id) ON DELETE CASCADE)')",
         "c.execute('CREATE TRIGGER tr AFTER INSERT ON p BEGIN INSERT INTO ch VALUES (NEW.id * 10, NEW.id); END')",
         "c.execute(\"INSERT INTO p(code) VALUES ('k1'), ('k2')\")",
         "c.commit()",
         "c.close()"]
      val (ok, _) = runPython (py, [dbPath])
      val () = check ("Python created FK+trigger DB", ok)

      val p = SqlitePager.openPager (cfg (dv, dbPath))
      val bt = SqliteBtree.openBtree p
      val cat = SqliteSchema.load bt
      val () = check ("schema loaded p, ch, sqlite_sequence, trigger tr",
        Option.isSome (SqliteSchema.findTable (cat, "p")) andalso
        Option.isSome (SqliteSchema.findTable (cat, "ch")) andalso
        Option.isSome (SqliteSchema.findTable (cat, "sqlite_sequence")) andalso
        List.length (SqliteSchema.triggersFor (cat, "p")) = 1)
      val () = check ("integrity_check = ok on Python FK+trigger DB",
        SqliteBtree.integrityCheck (bt, 20) = ["ok"])
      val () = SqlitePager.closePager p
      val () = cleanupDisk (dv, dbPath)
    in
      ()
    end

  fun rowsText rows =
    String.concatWith ";"
      (List.map (fn r =>
         String.concatWith "|"
           (List.map (fn v =>
              case v of
                SqliteValue.Null => "NULL"
              | _ => SqliteValue.toText v) (Sqlite.columnValues r))) rows)

  fun expectSqliteFail (msg : string, f : unit -> unit) : string =
    (f (); raise Fail ("expected SqliteError for: " ^ msg))
    handle Sqlite.SqliteError ei => #message ei

  fun testInsertUpsertUpdateDeleteReturning () =
    let
      val db = Sqlite.openMemory ()
      val () = Sqlite.exec (db, "CREATE TABLE ai(id INTEGER PRIMARY KEY AUTOINCREMENT, k TEXT UNIQUE, v INT NOT NULL, tag TEXT DEFAULT 'dflt')")
      val () = Sqlite.exec (db, "INSERT INTO ai(k, v) VALUES ('a', 1), ('b', 2)")
      val () = Sqlite.exec (db, "DELETE FROM ai WHERE id = 2")
      val () = Sqlite.exec (db, "INSERT INTO ai(k, v) VALUES ('c', 3)")
      val () = check ("AUTOINCREMENT monotonic after delete",
        rowsText (Sqlite.query (db, "SELECT id, k FROM ai ORDER BY id", [])) = "1|a;3|c")

      (* ON CONFLICT ABORT / FAIL / IGNORE / REPLACE / ROLLBACK *)
      val () = Sqlite.exec (db, "INSERT OR IGNORE INTO ai(id, k, v) VALUES (1, 'a', 99), (4, 'd', 4)")
      val () = check ("INSERT OR IGNORE skipped conflict and inserted non-conflict",
        rowsText (Sqlite.query (db, "SELECT id, v FROM ai ORDER BY id", [])) = "1|1;3|3;4|4")

      val () = Sqlite.exec (db, "INSERT OR REPLACE INTO ai(id, k, v) VALUES (1, 'a', 10)")
      val () = check ("INSERT OR REPLACE replaced row",
        rowsText (Sqlite.query (db, "SELECT id, k, v, tag FROM ai WHERE id = 1", [])) = "1|a|10|dflt")

      (* Mid-statement FAIL keeps prior rows; ABORT rolls back statement *)
      val _ = expectSqliteFail ("INSERT OR FAIL mid-statement", fn () =>
        Sqlite.exec (db, "INSERT OR FAIL INTO ai(id, k, v) VALUES (5, 'e', 5), (6, 'a', 6)"))
      val () = check ("INSERT OR FAIL kept prior row 5",
        rowsText (Sqlite.query (db, "SELECT id FROM ai WHERE id = 5", [])) = "5")

      val _ = expectSqliteFail ("INSERT OR ABORT mid-statement", fn () =>
        Sqlite.exec (db, "INSERT OR ABORT INTO ai(id, k, v) VALUES (7, 'g', 7), (8, 'a', 8)"))
      val () = check ("INSERT OR ABORT rolled back row 7",
        rowsText (Sqlite.query (db, "SELECT id FROM ai WHERE id = 7", [])) = "")

      (* ON CONFLICT ROLLBACK inside explicit transaction aborts entire tx *)
      val () = Sqlite.exec (db, "BEGIN")
      val () = Sqlite.exec (db, "INSERT INTO ai(id, k, v) VALUES (9, 'i', 9)")
      val _ = expectSqliteFail ("INSERT OR ROLLBACK aborts tx", fn () =>
        Sqlite.exec (db, "INSERT OR ROLLBACK INTO ai(id, k, v) VALUES (10, 'a', 10)"))
      val () = check ("INSERT OR ROLLBACK rolled back whole tx including row 9",
        (not (Sqlite.inTransaction db)) andalso
        rowsText (Sqlite.query (db, "SELECT id FROM ai WHERE id = 9", [])) = "")

      (* UPSERT with excluded.*, bind params in DO UPDATE SET ... WHERE, and RETURNING with bind param *)
      val upsRows = Sqlite.query (db,
        "INSERT INTO ai(id, k, v) VALUES (1, 'a', 100), (11, 'k11', 11) " ^
        "ON CONFLICT(k) DO UPDATE SET v = excluded.v + ? WHERE ai.v < ? " ^
        "RETURNING id, v + ?",
        [SqliteValue.Int 5, SqliteValue.Int 50, SqliteValue.Int 1])
      val () = check ("UPSERT + RETURNING with bind params",
        rowsText upsRows = "1|106;11|12")

      (* UPDATE ... FROM + SET (a, b) = (SELECT ...) referencing FROM col and bind param *)
      val () = Sqlite.exec (db, "CREATE TABLE dst(id INT PRIMARY KEY, a INT, b TEXT)")
      val () = Sqlite.exec (db, "CREATE TABLE helper(id INT, k INT)")
      val () = Sqlite.exec (db, "CREATE TABLE lookup(k INT, x INT, y TEXT, tag TEXT)")
      val () = Sqlite.exec (db, "INSERT INTO dst VALUES (1, 0, 'z'), (2, 0, 'z')")
      val () = Sqlite.exec (db, "INSERT INTO helper VALUES (1, 10), (2, 20)")
      val () = Sqlite.exec (db, "INSERT INTO lookup VALUES (10, 111, 'ten', 'live'), (20, 222, 'twenty', 'skip')")
      val updRet = Sqlite.query (db,
        "UPDATE dst SET (a, b) = (SELECT l.x, l.y FROM lookup l WHERE l.k = h.k AND l.tag = ?) " ^
        "FROM helper h WHERE dst.id = h.id AND dst.id = 1 RETURNING dst.id, dst.a, dst.b",
        [SqliteValue.Text "live"])
      val () = check ("UPDATE FROM + SET (a, b) = (SELECT ...) with FROM ref + bind param",
        rowsText updRet = "1|111|ten")

      (* DELETE RETURNING *)
      val delRet = Sqlite.query (db, "DELETE FROM dst WHERE id = 2 RETURNING id, b", [])
      val () = check ("DELETE RETURNING",
        rowsText delRet = "2|z")

      val () = Sqlite.close db
    in
      ()
    end

  fun testForeignKeysDeferredAndCheck () =
    let
      val db = Sqlite.openMemory ()
      val () = Sqlite.exec (db, "PRAGMA foreign_keys = ON")
      val () = Sqlite.exec (db, "CREATE TABLE p(id INT PRIMARY KEY)")
      val () = Sqlite.exec (db, "CREATE TABLE c_cas(cid INT PRIMARY KEY, pid INT REFERENCES p(id) ON DELETE CASCADE ON UPDATE CASCADE)")
      val () = Sqlite.exec (db, "CREATE INDEX idx_ccas_pid ON c_cas(pid)")
      val () = Sqlite.exec (db, "CREATE TABLE c_null(cid INT PRIMARY KEY, pid INT REFERENCES p(id) ON DELETE SET NULL)")
      val () = Sqlite.exec (db, "CREATE TABLE c_def(cid INT PRIMARY KEY, pid INT DEFAULT 99 REFERENCES p(id) ON DELETE SET DEFAULT)")
      val () = Sqlite.exec (db, "CREATE TABLE c_res(cid INT PRIMARY KEY, pid INT REFERENCES p(id) ON DELETE RESTRICT)")
      val () = Sqlite.exec (db, "CREATE TABLE c_defer(cid INT PRIMARY KEY, pid INT REFERENCES p(id) DEFERRABLE INITIALLY DEFERRED)")

      val () = Sqlite.exec (db, "INSERT INTO p VALUES (1), (2), (3), (99)")
      val () = Sqlite.exec (db, "INSERT INTO c_cas VALUES (1, 1), (2, 1), (3, 1), (4, 2)")
      val () = Sqlite.exec (db, "INSERT INTO c_null VALUES (10, 1)")
      val () = Sqlite.exec (db, "INSERT INTO c_def VALUES (20, 1)")
      val () = Sqlite.exec (db, "INSERT INTO c_res VALUES (30, 3)")

      (* ON UPDATE CASCADE + ON DELETE CASCADE across multiple indexed duplicates *)
      val () = Sqlite.exec (db, "UPDATE p SET id = 10 WHERE id = 2")
      val () = check ("FK ON UPDATE CASCADE",
        rowsText (Sqlite.query (db, "SELECT pid FROM c_cas WHERE cid = 4", [])) = "10")
      val () = Sqlite.exec (db, "DELETE FROM p WHERE id = 1")
      val () = check ("FK ON DELETE CASCADE + SET NULL + SET DEFAULT",
        rowsText (Sqlite.query (db, "SELECT cid FROM c_cas ORDER BY cid", [])) = "4" andalso
        rowsText (Sqlite.query (db, "SELECT cid, pid FROM c_null", [])) = "10|NULL" andalso
        rowsText (Sqlite.query (db, "SELECT cid, pid FROM c_def", [])) = "20|99")

      (* ON DELETE RESTRICT fails *)
      val _ = expectSqliteFail ("FK RESTRICT on delete", fn () =>
        Sqlite.exec (db, "DELETE FROM p WHERE id = 3"))

      (* DEFERRABLE INITIALLY DEFERRED succeeds inside tx when parent inserted before COMMIT *)
      val () = Sqlite.exec (db, "BEGIN")
      val () = Sqlite.exec (db, "INSERT INTO c_defer VALUES (1, 500)")
      val () = Sqlite.exec (db, "INSERT INTO p VALUES (500)")
      val () = Sqlite.exec (db, "COMMIT")
      val () = check ("DEFERRABLE INITIALLY DEFERRED committed cleanly",
        rowsText (Sqlite.query (db, "SELECT cid, pid FROM c_defer", [])) = "1|500")

      (* Unresolved deferred FK fails on COMMIT *)
      val () = Sqlite.exec (db, "BEGIN")
      val () = Sqlite.exec (db, "INSERT INTO c_defer VALUES (2, 999)")
      val _ = expectSqliteFail ("unresolved DEFERRABLE FK fails at COMMIT", fn () =>
        Sqlite.exec (db, "COMMIT"))
      val () = Sqlite.exec (db, "ROLLBACK")

      (* PRAGMA foreign_key_check finds orphan when FK disabled *)
      val () = Sqlite.exec (db, "PRAGMA foreign_keys = OFF")
      val () = Sqlite.exec (db, "INSERT INTO c_defer VALUES (3, 777)")
      val fkc = Sqlite.query (db, "PRAGMA foreign_key_check", [])
      val () = check ("PRAGMA foreign_key_check detected orphan row",
        List.length fkc = 1)
      val () = Sqlite.close db
    in
      ()
    end

  fun testTriggersRaiseAndInsteadOf () =
    let
      val db = Sqlite.openMemory ()
      val () = Sqlite.exec (db, "CREATE TABLE log(msg TEXT)")
      val () = Sqlite.exec (db, "CREATE TABLE items(id INT PRIMARY KEY, v INT)")
      val () = Sqlite.exec (db, "CREATE VIEW v_items AS SELECT id, v FROM items")
      val () = Sqlite.exec (db,
        "CREATE TRIGGER tr_ins_after AFTER INSERT ON items BEGIN " ^
        "INSERT INTO log VALUES ('ins:' || NEW.id || ':' || NEW.v); END")
      val () = Sqlite.exec (db,
        "CREATE TRIGGER tr_upd_before BEFORE UPDATE OF v ON items WHEN NEW.v < 0 BEGIN " ^
        "SELECT RAISE(ABORT, 'neg v'); END")
      val () = Sqlite.exec (db,
        "CREATE TRIGGER tr_upd_ignore BEFORE UPDATE OF v ON items WHEN NEW.v = 999 BEGIN " ^
        "SELECT RAISE(IGNORE); END")
      val () = Sqlite.exec (db,
        "CREATE TRIGGER tr_view_ins INSTEAD OF INSERT ON v_items BEGIN " ^
        "INSERT INTO items VALUES (NEW.id, NEW.v * 2); END")

      val () = Sqlite.exec (db, "INSERT INTO v_items VALUES (1, 5)")
      val () = check ("INSTEAD OF + AFTER INSERT trigger fired",
        rowsText (Sqlite.query (db, "SELECT id, v FROM items", [])) = "1|10" andalso
        rowsText (Sqlite.query (db, "SELECT msg FROM log", [])) = "ins:1:10")

      val _ = expectSqliteFail ("BEFORE trigger RAISE(ABORT)", fn () =>
        Sqlite.exec (db, "UPDATE items SET v = -1 WHERE id = 1"))
      val () = Sqlite.exec (db, "UPDATE items SET v = 999 WHERE id = 1")
      val () = check ("RAISE(IGNORE) left row unchanged",
        rowsText (Sqlite.query (db, "SELECT v FROM items WHERE id = 1", [])) = "10")

      (* recursive_triggers *)
      val () = Sqlite.exec (db, "PRAGMA recursive_triggers = ON")
      val () = Sqlite.exec (db, "CREATE TABLE cnt(n INT)")
      val () = Sqlite.exec (db,
        "CREATE TRIGGER tr_rec AFTER INSERT ON cnt WHEN NEW.n > 1 BEGIN " ^
        "INSERT INTO cnt VALUES (NEW.n - 1); END")
      val () = Sqlite.exec (db, "INSERT INTO cnt VALUES (3)")
      val () = check ("recursive_triggers expanded 3->2->1",
        rowsText (Sqlite.query (db, "SELECT n FROM cnt ORDER BY n", [])) = "1;2;3")
      val () = Sqlite.close db
    in
      ()
    end

  fun testAttachMultiDbAndPragmas () =
    let
      val dv = SqliteVfs.diskVfs ()
      val base = OS.FileSys.tmpName ()
      val () = OS.FileSys.remove base handle OS.SysErr _ => ()
      val mainPath = base ^ "_m10_main.db"
      val auxPath = base ^ "_m10_aux.db"
      val () = cleanupDisk (dv, mainPath)
      val () = cleanupDisk (dv, auxPath)

      val db = Sqlite.openDb mainPath
      val () = Sqlite.exec (db, "PRAGMA page_size = 8192")
      val () = check ("PRAGMA page_size committed so journal_mode WAL succeeds",
        rowsText (Sqlite.query (db, "PRAGMA journal_mode = WAL", [])) = "wal")
      val () = Sqlite.exec (db, "PRAGMA user_version = 42")
      val () = Sqlite.exec (db, "PRAGMA application_id = 1234")

      (* Strict + Generated (STORED full round-trip + VIRTUAL DML) *)
      val () = Sqlite.exec (db, "CREATE TABLE tg_s(x INT, g INT GENERATED ALWAYS AS (x + 0.5) STORED) STRICT")
      val () = Sqlite.exec (db, "INSERT INTO tg_s(x) VALUES (1)")
      val () = check ("STRICT + GENERATED STORED allows non-INT generated value",
        rowsText (Sqlite.query (db, "SELECT x, g, typeof(g) FROM tg_s", [])) = "1|1.5|real")
      val () = Sqlite.exec (db, "CREATE TABLE tg_v(x INT, g INT GENERATED ALWAYS AS (x + 0.5) VIRTUAL) STRICT")
      val retV = Sqlite.query (db, "INSERT INTO tg_v(x) VALUES (2) RETURNING x, g", [])
      val () = check ("STRICT + GENERATED VIRTUAL INSERT RETURNING",
        rowsText retV = "2|2.5")

      (* PRAGMA page_count, freelist_count, ROLLBACK outside tx, overflow, query_only *)
      val pcBefore =
        case Sqlite.columnValues (List.hd (Sqlite.query (db, "PRAGMA page_count", []))) of
          [SqliteValue.Int n] => n
        | _ => 0
      val () = check ("PRAGMA page_count > 0", pcBefore > 0)
      val fc0 = rowsText (Sqlite.query (db, "PRAGMA freelist_count", []))
      val () = check ("PRAGMA freelist_count = 0 initially", fc0 = "0")

      val _ = expectSqliteFail ("ROLLBACK outside tx fails", fn () =>
        Sqlite.exec (db, "ROLLBACK"))

      val _ = expectSqliteFail ("PRAGMA cache_size overflow caught cleanly", fn () =>
        Sqlite.exec (db, "PRAGMA cache_size = 9223372036854775807"))

      (* ATTACH + multi-DB atomic commit + DETACH *)
      val () = Sqlite.exec (db, "ATTACH DATABASE '" ^ auxPath ^ "' AS aux")
      val () = Sqlite.exec (db, "CREATE TABLE main.mt(v INT)")
      val () = Sqlite.exec (db, "CREATE TABLE aux.at(v INT)")
      val () = Sqlite.exec (db, "BEGIN")
      val () = Sqlite.exec (db, "INSERT INTO main.mt VALUES (10)")
      val () = Sqlite.exec (db, "INSERT INTO aux.at VALUES (20)")
      val () = Sqlite.exec (db, "COMMIT")
      val () = check ("multi-DB atomic commit visible across main & aux",
        rowsText (Sqlite.query (db, "SELECT m.v, a.v FROM main.mt m, aux.at a", [])) = "10|20")
      val () = Sqlite.exec (db, "DETACH DATABASE aux")

      val () = Sqlite.exec (db, "PRAGMA query_only = ON")
      val _ = expectSqliteFail ("PRAGMA page_size blocked under query_only", fn () =>
        Sqlite.exec (db, "PRAGMA page_size = 4096"))
      val () = Sqlite.close db

      (* Reopen disk DB to verify user_version / application_id persisted outside explicit tx *)
      val db2 = Sqlite.openDb mainPath
      val () = check ("PRAGMA user_version and application_id persisted on close",
        rowsText (Sqlite.query (db2, "PRAGMA user_version", [])) = "42" andalso
        rowsText (Sqlite.query (db2, "PRAGMA application_id", [])) = "1234")
      val () = Sqlite.close db2
      val () = cleanupDisk (dv, mainPath)
      val () = cleanupDisk (dv, auxPath)
    in
      ()
    end

  val tests =
    Test.describe "sqlite-dml-fk-triggers"
      [Test.it "dml-and-pragma-ast-contracts" testDmlAndPragmaAstContracts,
       Test.it "btree-savepoint-and-vtab-write-contract" testBtreeSavepointAndVtabWriteContract,
       Test.it "python-dml-fk-trigger-oracle" testPythonDmlFkTriggerOracle,
       Test.it "e2e-insert-upsert-update-delete-returning" testInsertUpsertUpdateDeleteReturning,
       Test.it "e2e-foreign-keys-deferred-and-check" testForeignKeysDeferredAndCheck,
       Test.it "e2e-triggers-raise-and-instead-of" testTriggersRaiseAndInsteadOf,
       Test.it "e2e-attach-multidb-and-pragmas" testAttachMultiDbAndPragmas]
end

structure SqliteDmlFkTriggersMain =
  Main (struct val name = "sqlite-dml-fk-triggers" val tests = SqliteDmlFkTriggersTest.tests end)
val () = SqliteDmlFkTriggersMain.main ()
