(* libraries: test/unit sqlite *)
(* Regression tests for WAL snapshot isolation under explicit BEGIN and
   opening uncheckpointed WAL databases whose .db file has 0 bytes on disk. *)
structure SqliteWalRegressionsTest =
struct
  val check = Expect.that

  fun cleanupFiles (p : string) : unit =
    List.app (fn f => OS.FileSys.remove f handle OS.SysErr _ => ())
      [p, p ^ "-wal", p ^ "-shm", p ^ "-journal"]

  fun testExplicitBeginWalSnapshotIsolation () : unit =
    let
      val base = OS.FileSys.tmpName ()
      val () = OS.FileSys.remove base handle OS.SysErr _ => ()
      val p = base ^ ".db"
      val () = cleanupFiles p
      val dbW = Sqlite.openDb p
      val () = Sqlite.exec (dbW,
        "CREATE TABLE t (id INTEGER PRIMARY KEY, val TEXT); " ^
        "PRAGMA journal_mode = WAL; PRAGMA wal_autocheckpoint = 0; " ^
        "INSERT INTO t VALUES (1, 'v1');")
      val roOpts =
        {vfs = NONE, readOnly = true, create = false, uri = false,
         cachePages = NONE, busyTimeoutMs = SOME 0}
      val dbRo = Sqlite.openWith (p, roOpts)
      val () = Sqlite.exec (dbRo, "BEGIN;")
      val c1 = Option.map (fn r => Sqlite.colInt (r, 0))
        (Sqlite.queryOne (dbRo, "SELECT count(*) FROM t;", []))
      val () = check ("ro BEGIN initial count = 1", c1 = SOME 1)
      val () = Sqlite.exec (dbW, "INSERT INTO t VALUES (2, 'v2');")
      val c2 = Option.map (fn r => Sqlite.colInt (r, 0))
        (Sqlite.queryOne (dbRo, "SELECT count(*) FROM t;", []))
      val () = check ("ro BEGIN snapshot isolated count = 1", c2 = SOME 1)
      val ckBusy = Option.map (fn r => Sqlite.colInt (r, 0))
        (Sqlite.queryOne (dbW, "PRAGMA wal_checkpoint(TRUNCATE);", []))
      val () = check ("ro BEGIN holds WAL_READ_LOCK blocking checkpoint", ckBusy = SOME 1)
      val () = Sqlite.exec (dbRo, "COMMIT;")
      val () = Sqlite.close dbRo
      val ckDone = Sqlite.queryOne (dbW, "PRAGMA wal_checkpoint(TRUNCATE);", [])
      val () = check ("checkpoint succeeds after ro closes",
        case ckDone of
          SOME r => Sqlite.colInt (r, 0) = 0 andalso Sqlite.colInt (r, 1) = 0
        | NONE => false)
      val () = Sqlite.close dbW
      val () = cleanupFiles p
    in
      ()
    end

  fun testUncheckpointedZeroByteDbWalOpen () : unit =
    let
      val base = OS.FileSys.tmpName ()
      val () = OS.FileSys.remove base handle OS.SysErr _ => ()
      val p = base ^ ".db"
      val () = cleanupFiles p
      val dbW = Sqlite.openDb p
      val () = Sqlite.exec (dbW,
        "PRAGMA journal_mode = WAL; PRAGMA wal_autocheckpoint = 0; " ^
        "CREATE TABLE t (id INTEGER PRIMARY KEY, val TEXT); " ^
        "INSERT INTO t VALUES (1, 'from_wal_only');")
      val roOpts =
        {vfs = NONE, readOnly = true, create = false, uri = false,
         cachePages = NONE, busyTimeoutMs = SOME 0}
      val dbRo = Sqlite.openWith (p, roOpts)
      val v = Option.map (fn r => Sqlite.colText (r, 0))
        (Sqlite.queryOne (dbRo, "SELECT val FROM t WHERE id = 1;", []))
      val () = check ("ro sees table created in uncheckpointed WAL when .db is 0 bytes",
        v = SOME "from_wal_only")
      val () = Sqlite.close dbRo
      val () = Sqlite.close dbW
      val () = cleanupFiles p
    in
      ()
    end

  fun testCrossProcessPythonReadsFreshRuneWal () : unit =
    let
      val base = OS.FileSys.tmpName ()
      val () = OS.FileSys.remove base handle OS.SysErr _ => ()
      val p = base ^ ".db"
      val () = cleanupFiles p
      val dbW = Sqlite.openDb p
      val () = Sqlite.exec (dbW,
        "PRAGMA journal_mode = WAL; PRAGMA wal_autocheckpoint = 0; " ^
        "CREATE TABLE z (id INTEGER PRIMARY KEY, txt TEXT); " ^
        "INSERT INTO z VALUES (1, 'from_rune_wal');")
      val dbSize = OS.FileSys.fileSize p handle OS.SysErr _ => 0
      val () = check ("fresh WAL DB initializes page 1 on disk (non-zero .db)", dbSize >= 512)
      val () =
        if OS.FileSys.access ("/usr/bin/python3", [OS.FileSys.A_EXEC]) then
          let
            val {infd = rFd, outfd = wFd} = Posix.IO.pipe ()
            val wFdStr = Int.toString (SysWord.toInt (Posix.FileSys.fdToWord wFd))
            val pyCode = String.concatWith "\n"
              ["import os, sys, sqlite3",
               "db_path, out_fd = sys.argv[1], int(sys.argv[2])",
               "try:",
               "    c = sqlite3.connect(db_path, timeout=5.0)",
               "    rows = c.execute('SELECT id, txt FROM z ORDER BY id').fetchall()",
               "    c.close()",
               "    os.write(out_fd, ('OK:' + repr(rows)).encode())",
               "except Exception as e:",
               "    os.write(out_fd, ('ERR:' + str(e)).encode())"]
            val pid =
              case Posix.Process.fork () of
                NONE =>
                  (Posix.IO.close rFd;
                   Posix.Process.execp ("/usr/bin/python3", ["/usr/bin/python3", "-c", pyCode, p, wFdStr])
                   handle _ => Posix.Process.exit 0w127)
              | SOME cpid => cpid
            val () = Posix.IO.close wFd
            val msgBytes = Posix.IO.readVec (rFd, 256)
            val () = Posix.IO.close rFd
            val (_, st) = Posix.Process.waitpid (Posix.Process.W_CHILD pid, [])
            val msg = Byte.bytesToString msgBytes
          in
            check ("python3 exited cleanly", st = Posix.Process.W_EXITED);
            check ("python3 reads fresh Rune WAL table z: " ^ msg,
              msg = "OK:[(1, 'from_rune_wal')]")
          end
        else ()
      val () = Sqlite.close dbW
      val () = cleanupFiles p
    in
      ()
    end

  fun testRollbackToWalAutoDetect () : unit =
    let
      val base = OS.FileSys.tmpName ()
      val () = OS.FileSys.remove base handle OS.SysErr _ => ()
      val p = base ^ ".db"
      val () = cleanupFiles p
      val db1 = Sqlite.openDb p
      val () = Sqlite.exec (db1,
        "CREATE TABLE t (id INTEGER PRIMARY KEY, v TEXT); " ^
        "INSERT INTO t VALUES (1, 'one');")
      val db2 = Sqlite.openDb p
      val c1 = Option.map (fn r => Sqlite.colInt (r, 0))
        (Sqlite.queryOne (db2, "SELECT count(*) FROM t;", []))
      val () = check ("db2 initial rollback read count = 1", c1 = SOME 1)
      val () = Sqlite.exec (db1,
        "PRAGMA journal_mode = WAL; PRAGMA wal_autocheckpoint = 0; " ^
        "INSERT INTO t VALUES (2, 'two');")
      val c2 = Option.map (fn r => Sqlite.colInt (r, 0))
        (Sqlite.queryOne (db2, "SELECT count(*) FROM t;", []))
      val () = check ("db2 auto-detects WAL switch on non-empty DB and sees count = 2", c2 = SOME 2)
      val () = Sqlite.close db2
      val jmBack = Option.map (fn r => Sqlite.colText (r, 0))
        (Sqlite.queryOne (db1, "PRAGMA journal_mode = DELETE;", []))
      val () = check ("db1 switches cleanly back from WAL to DELETE", jmBack = SOME "delete")
      val () = Sqlite.exec (db1, "INSERT INTO t VALUES (3, 'three');")
      val c3 = Option.map (fn r => Sqlite.colInt (r, 0))
        (Sqlite.queryOne (db1, "SELECT count(*) FROM t;", []))
      val () = check ("db1 sees count = 3 after leaving WAL", c3 = SOME 3)
      val () = Sqlite.close db1
      val () = cleanupFiles p
    in
      ()
    end

  fun testJsonUtilEdgeCases () : unit =
    let
      val db = Sqlite.openDb ":memory:"
      val bigIntTy = Option.map (fn r => Sqlite.colText (r, 0))
        (Sqlite.queryOne (db, "SELECT typeof(json_extract('9223372036854775808', '$'));", []))
      val () = check ("json_extract huge int promotes to real without Overflow", bigIntTy = SOME "real")
      val hugeIdx = Option.map (fn r => Sqlite.colInt (r, 0))
        (Sqlite.queryOne (db, "SELECT json_extract('[1,2]', '$[99999999999999999999999]') IS NULL;", []))
      val () = check ("json_extract huge array index returns NULL", hugeIdx = SOME 1)
      val hugeTail = Option.map (fn r => Sqlite.colInt (r, 0))
        (Sqlite.queryOne (db, "SELECT json_extract('[1,2]', '$[#-99999999999999999999999]') IS NULL;", []))
      val () = check ("json_extract huge tail offset returns NULL", hugeTail = SOME 1)
      val hugeArrow = Option.map (fn r => Sqlite.colInt (r, 0))
        (Sqlite.queryOne (db, "SELECT ('[1,2]' -> '99999999999999999999999') IS NULL;", []))
      val () = check ("json arrow huge numeric key returns NULL", hugeArrow = SOME 1)
      val () = Sqlite.close db
    in
      ()
    end

  val tests =
    Test.describe "sqlite-wal-regressions"
      [Test.it "explicit-begin-wal-snapshot-isolation" testExplicitBeginWalSnapshotIsolation,
       Test.it "uncheckpointed-zero-byte-db-wal-open" testUncheckpointedZeroByteDbWalOpen,
       Test.it "cross-process-python-reads-fresh-rune-wal" testCrossProcessPythonReadsFreshRuneWal,
       Test.it "rollback-to-wal-auto-detect" testRollbackToWalAutoDetect,
       Test.it "json-util-edge-cases" testJsonUtilEdgeCases]
end

structure SqliteWalRegressionsMain =
  Main (struct val name = "sqlite-wal-regressions" val tests = SqliteWalRegressionsTest.tests end)
val () = SqliteWalRegressionsMain.main ()
