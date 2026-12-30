(* libraries: test/unit sqlite collections random *)
(* M15 Antithesis / FoundationDB-style deterministic simulation & fault-injection
   suites for lib/sqlite over SimVfs:
     1. Exhaustive Power-Cut Sweep (Rollback Journal & WAL, clean/reorder/torn
        512-byte sectors across >= 5,000 simulated power cuts & fault injections,
        strict Atomicity + post-commit Durability, plus Python 3 sqlite3 checks)
     2. I/O Error & Space Exhaustion Injection (failAfterWrites, failAfterSyncs,
        enospcLimitBytes, shortReadRatePpm, ioErrorRatePpm across DDL, DML,
        VACUUM, wal_checkpoint, FTS5, and R*Tree)
     3. Multi-Connection Deterministic Interleaving & Wing-Gong / Jepsen Strict
        Serializability Oracle + automatic seed-based counterexample shrinker
     4. Corrupt-Database Fuzzer (DB headers, varints, cell pointers, freeblock
        cycles, overflow cycles, freelist cycles, WAL checksums) *)
structure SqliteSimFaultsTest =
struct
  val check = Expect.that

  (* ====================================================================== *)
  (* Common Helpers                                                         *)
  (* ====================================================================== *)

  fun repeatStr (s : string, n : int) : string =
    let
      fun loop (k, acc) =
        if k <= 0 then String.concat acc
        else loop (k - 1, s :: acc)
    in
      loop (n, [])
    end

  fun simOpenOpts (v : SqliteVfs.vfs, cachePages : int, busyMs : int) : Sqlite.open_options =
    {vfs = SOME v,
     readOnly = false,
     create = true,
     uri = false,
     cachePages = SOME cachePages,
     busyTimeoutMs = SOME busyMs}

  fun integrityOk (db : Sqlite.db) : bool =
    case Sqlite.queryOne (db, "PRAGMA integrity_check", []) of
      SOME r => Sqlite.colText (r, 0) = "ok"
    | NONE => false

  fun snapshotState (db : Sqlite.db) : string =
    let
      val rows = Sqlite.query (db, "SELECT k, bal, length(payload) FROM t ORDER BY k", [])
    in
      String.concatWith ";"
        (List.map (fn r =>
          Int64.toString (Sqlite.colInt64 (r, 0)) ^ ":"
          ^ Int64.toString (Sqlite.colInt64 (r, 1)) ^ ":"
          ^ Int.toString (Sqlite.colInt (r, 2))) rows)
    end

  fun verifySnapshotWithPython (snap : (string * Word8Vector.vector) list, simBase : string, tag : string) : bool =
    let
      val tmpBase = OS.FileSys.tmpName ()
      val () = OS.FileSys.remove tmpBase handle OS.SysErr _ => ()
      val tmpDir = tmpBase ^ "_py_" ^ tag
      val () = OS.FileSys.mkDir tmpDir
      val dbName = OS.Path.file simBase
      val pyDbPath = OS.Path.concat (tmpDir, dbName)
      val writtenPaths : string list ref = ref []

      fun writeVec (path : string, vec : Word8Vector.vector) : unit =
        let
          val out = BinIO.openOut path
          val () = BinIO.output (out, vec)
          val () = BinIO.closeOut out
        in
          writtenPaths := path :: !writtenPaths
        end

      val hasDb = ref false
      val () =
        List.app (fn (simPath, bytes) =>
          let
            val fname = OS.Path.file simPath
          in
            if fname = dbName then
              (hasDb := true; writeVec (OS.Path.concat (tmpDir, fname), bytes))
            else if fname = dbName ^ "-wal" orelse fname = dbName ^ "-journal" then
              writeVec (OS.Path.concat (tmpDir, fname), bytes)
            else ()
          end) snap

      val pyOk =
        if not (!hasDb) then true
        else
          let
            val {infd, outfd} = Posix.IO.pipe ()
            val outFdStr = Int.toString (SysWord.toInt (Posix.FileSys.fdToWord outfd))
            val pyCode =
              "import os, sys, sqlite3\n"
              ^ "c = sqlite3.connect(sys.argv[1])\n"
              ^ "ic = c.execute('PRAGMA integrity_check').fetchall()\n"
              ^ "c.close()\n"
              ^ "os.write(int(sys.argv[2]), (ic[0][0] if ic else 'none').encode())\n"
            val pid =
              case Posix.Process.fork () of
                NONE =>
                  (Posix.IO.close infd;
                   Posix.Process.execp ("python3", ["python3", "-c", pyCode, pyDbPath, outFdStr])
                   handle _ => Posix.Process.exit 0w127)
              | SOME p => p
            val () = Posix.IO.close outfd
            fun readAll acc =
              let val v = Posix.IO.readVec (infd, 1024)
              in
                if Word8Vector.length v = 0 then Byte.bytesToString (Word8Vector.concat (List.rev acc))
                else readAll (v :: acc)
              end
            val out = readAll []
            val () = Posix.IO.close infd
            val (_, st) = Posix.Process.waitpid (Posix.Process.W_CHILD pid, [])
          in
            st = Posix.Process.W_EXITED andalso out = "ok"
          end

      val () = List.app (fn p => OS.FileSys.remove p handle OS.SysErr _ => ()) (!writtenPaths)
      val () = OS.FileSys.rmDir tmpDir handle OS.SysErr _ => ()
    in
      pyOk
    end

  (* ====================================================================== *)
  (* Suite 1: Exhaustive Power-Cut Sweep (Rollback Journal & WAL)           *)
  (* ====================================================================== *)

  datatype crash_mode =
      CrashClean
    | CrashReorder
    | CrashTornReorder
    | CrashTornOnly

  fun makeCfg (seed : Word64.word, mode : crash_mode, failW : int option, failS : int option)
      : SqliteVfs.sim_config =
    let
      val (tear, reorder) =
        case mode of
          CrashClean => (false, false)
        | CrashReorder => (false, true)
        | CrashTornReorder => (true, true)
        | CrashTornOnly => (true, false)
    in
      {seed = seed,
       sectorSize = 512,
       failAfterWrites = failW,
       failAfterSyncs = failS,
       ioErrorRatePpm = 0,
       shortReadRatePpm = 0,
       enospcLimitBytes = NONE,
       tearSectorOnCrash = tear,
       reorderUnflushed = reorder}
    end

  val totalPowerCutsAndFaults : int ref = ref 0

  fun runSweepScenario
        (label : string,
         dbPath : string,
         isWal : bool,
         setupFn : Sqlite.db -> unit,
         targetFn : Sqlite.db -> unit,
         pyCheckTag : string option) : unit =
    let
      (* 1. Clean baseline run to record W0, S0, W1, S1, S_before, S_after *)
      val (env0, v0) = SqliteVfs.simVfs (makeCfg (0w1001, CrashClean, NONE, NONE))
      val db0 = Sqlite.openWith (dbPath, simOpenOpts (v0, 16, 0))
      val () = setupFn db0
      val sBefore = snapshotState db0
      val st0 = SqliteVfs.simStats env0
      val w0 = #writes st0
      val s0 = #syncs st0
      val () = targetFn db0
      val sAfter = snapshotState db0
      val st1 = SqliteVfs.simStats env0
      val w1 = #writes st1
      val s1 = #syncs st1
      val () = Sqlite.close db0

      val nWrites = w1 - w0
      val nSyncs = s1 - s0
      val () = check (label ^ " performed writes", nWrites > 0)
      val () = check (label ^ " performed syncs", nSyncs > 0)

      val pyTestedRef = ref false

      fun checkStep (mode : crash_mode, seedBase : Word64.word, failW : int option, failS : int option, isPostCommit : bool) : unit =
        let
          val (env, v) = SqliteVfs.simVfs (makeCfg (seedBase, mode, NONE, NONE))
          val db = Sqlite.openWith (dbPath, simOpenOpts (v, 16, 0))
          val () = setupFn db
          val () = SqliteVfs.simSetConfig (env, makeCfg (seedBase, mode, failW, failS))
          val committed =
            (targetFn db; true)
            handle Sqlite.SqliteError _ => false
          val () = SqliteVfs.simPowerCut env
          val () = totalPowerCutsAndFaults := !totalPowerCutsAndFaults + 1
          val () = SqliteVfs.simSetConfig (env, makeCfg (seedBase, CrashClean, NONE, NONE))

          (* Optional Python 3 sqlite3 check on a representative mid-crash snapshot *)
          val () =
            case (pyCheckTag, !pyTestedRef, failW) of
              (SOME tag, false, SOME fw) =>
                if fw = w0 + (nWrites div 2) then
                  (pyTestedRef := true;
                   check (label ^ " python3 integrity_check on crash snapshot",
                     verifySnapshotWithPython (SqliteVfs.simSnapshotDisk env, dbPath, tag)))
                else ()
            | _ => ()

          val dbRec = Sqlite.openWith (dbPath, simOpenOpts (v, 16, 0))
          val () =
            if isWal then
              ignore (Sqlite.exec (dbRec, "PRAGMA journal_mode = WAL") handle Sqlite.SqliteError _ => ())
            else ()
          val icOk = integrityOk dbRec
          val sRec = snapshotState dbRec
          val () = Sqlite.close dbRec
          val validState =
            if isPostCommit orelse committed then sRec = sAfter
            else sRec = sBefore orelse sRec = sAfter
        in
          (if not icOk then
             check (label ^ " integrity_check=ok after crash", false)
           else if not validState then
             check (label ^ " atomicity/durability violated after crash", false)
           else ())
        end
        handle Sqlite.SqliteError info =>
          check (label ^ " unexpected SqliteError: " ^ #message info, false)

      val modes = [CrashClean, CrashReorder, CrashTornReorder, CrashTornOnly]
      fun sweepMode (mIdx : int, mode : crash_mode) : unit =
        let
          fun loopW k =
            if k > nWrites then ()
            else
              (checkStep (mode, Word64.fromInt (10000 + mIdx * 1000 + k), SOME (w0 + k), NONE, false);
               loopW (k + 1))
          fun loopS s =
            if s > nSyncs then ()
            else
              (checkStep (mode, Word64.fromInt (20000 + mIdx * 1000 + s), NONE, SOME (s0 + s), false);
               loopS (s + 1))
        in
          loopW 1;
          loopS 1;
          (* Post-commit durability check *)
          checkStep (mode, Word64.fromInt (30000 + mIdx), NONE, NONE, true)
        end

      val () =
        let
          fun mLoop (_, []) = ()
            | mLoop (i, m :: rest) = (sweepMode (i, m); mLoop (i + 1, rest))
        in
          mLoop (0, modes)
        end
    in
      check (label ^ " exhaustive power-cut sweep passed", true)
    end

  fun testExhaustivePowerCutSweeps () =
    let
      (* A. Rollback Journal (DELETE): B-tree splits + overflow chain *)
      val () = runSweepScenario
        ("powercut-rollback-btree-overflow",
         "/sim/pc_rb_btree.db",
         false,
         fn db =>
           (Sqlite.exec (db, "PRAGMA page_size = 512");
            Sqlite.exec (db, "CREATE TABLE t(k INTEGER PRIMARY KEY, bal INTEGER, payload TEXT)");
            Sqlite.exec (db, "PRAGMA journal_mode = DELETE");
            Sqlite.exec (db, "PRAGMA synchronous = FULL");
            Sqlite.withTransaction db SqliteSql.TxImmediate (fn _ =>
              let
                fun ins i =
                  if i > 18 then ()
                  else (Sqlite.execParams (db, "INSERT INTO t VALUES (?, ?, ?)",
                          [SqliteValue.Int (Int64.fromInt i),
                           SqliteValue.Int (Int64.fromInt (i * 10)),
                           SqliteValue.Text (repeatStr ("a", 40))]);
                        ins (i + 1))
              in
                ins 1
              end)),
         fn db =>
           Sqlite.withTransaction db SqliteSql.TxImmediate (fn _ =>
             (Sqlite.exec (db, "UPDATE t SET bal = bal + 5 WHERE k <= 4");
              Sqlite.execParams (db, "INSERT INTO t VALUES (100, 999, ?)",
                [SqliteValue.Text (repeatStr ("O", 900))]);
              Sqlite.execParams (db, "INSERT INTO t VALUES (101, 1000, ?)",
                [SqliteValue.Text (repeatStr ("P", 45))]);
              Sqlite.execParams (db, "INSERT INTO t VALUES (102, 1001, ?)",
                [SqliteValue.Text (repeatStr ("Q", 45))]))),
         SOME "rb_btree")

      (* B. Rollback Journal (TRUNCATE): freelist pops + delete + re-insert *)
      val () = runSweepScenario
        ("powercut-rollback-freelist-pop",
         "/sim/pc_rb_fl.db",
         false,
         fn db =>
           (Sqlite.exec (db, "PRAGMA page_size = 512");
            Sqlite.exec (db, "CREATE TABLE t(k INTEGER PRIMARY KEY, bal INTEGER, payload TEXT)");
            Sqlite.exec (db, "PRAGMA journal_mode = TRUNCATE");
            Sqlite.exec (db, "PRAGMA synchronous = FULL");
            Sqlite.withTransaction db SqliteSql.TxImmediate (fn _ =>
              let
                fun ins i =
                  if i > 16 then ()
                  else (Sqlite.execParams (db, "INSERT INTO t VALUES (?, ?, ?)",
                          [SqliteValue.Int (Int64.fromInt i),
                           SqliteValue.Int (Int64.fromInt i),
                           SqliteValue.Text (repeatStr ("f", 90))]);
                        ins (i + 1))
              in
                ins 1
              end);
            Sqlite.exec (db, "DELETE FROM t WHERE k <= 8")),
         fn db =>
           Sqlite.withTransaction db SqliteSql.TxImmediate (fn _ =>
             let
               fun ins i =
                 if i > 24 then ()
                 else (Sqlite.execParams (db, "INSERT INTO t VALUES (?, ?, ?)",
                         [SqliteValue.Int (Int64.fromInt i),
                          SqliteValue.Int (Int64.fromInt (i * 2)),
                          SqliteValue.Text (repeatStr ("g", 90))]);
                       ins (i + 1))
             in
               ins 17
             end),
         NONE)

      (* C. Rollback Journal: VACUUM *)
      val () = runSweepScenario
        ("powercut-rollback-vacuum",
         "/sim/pc_rb_vac.db",
         false,
         fn db =>
           (Sqlite.exec (db, "PRAGMA page_size = 512");
            Sqlite.exec (db, "CREATE TABLE t(k INTEGER PRIMARY KEY, bal INTEGER, payload TEXT)");
            Sqlite.exec (db, "PRAGMA journal_mode = DELETE");
            Sqlite.exec (db, "PRAGMA synchronous = FULL");
            Sqlite.withTransaction db SqliteSql.TxImmediate (fn _ =>
              let
                fun ins i =
                  if i > 16 then ()
                  else (Sqlite.execParams (db, "INSERT INTO t VALUES (?, ?, ?)",
                          [SqliteValue.Int (Int64.fromInt i),
                           SqliteValue.Int (Int64.fromInt i),
                           SqliteValue.Text (repeatStr ("v", 90))]);
                        ins (i + 1))
              in
                ins 1
              end);
            Sqlite.exec (db, "DELETE FROM t WHERE k <= 10")),
         fn db => Sqlite.exec (db, "VACUUM"),
         NONE)

      (* D. WAL multi-page commits *)
      val () = runSweepScenario
        ("powercut-wal-commit",
         "/sim/pc_wal_commit.db",
         true,
         fn db =>
           (Sqlite.exec (db, "PRAGMA page_size = 512");
            Sqlite.exec (db, "CREATE TABLE t(k INTEGER PRIMARY KEY, bal INTEGER, payload TEXT)");
            Sqlite.exec (db, "PRAGMA journal_mode = WAL");
            Sqlite.exec (db, "PRAGMA synchronous = FULL");
            Sqlite.exec (db, "PRAGMA wal_autocheckpoint = 0");
            Sqlite.withTransaction db SqliteSql.TxImmediate (fn _ =>
              let
                fun ins i =
                  if i > 12 then ()
                  else (Sqlite.execParams (db, "INSERT INTO t VALUES (?, ?, ?)",
                          [SqliteValue.Int (Int64.fromInt i),
                           SqliteValue.Int (Int64.fromInt i),
                           SqliteValue.Text (repeatStr ("w", 50))]);
                        ins (i + 1))
              in
                ins 1
              end);
            Sqlite.exec (db, "PRAGMA wal_checkpoint(TRUNCATE)")),
         fn db =>
           Sqlite.withTransaction db SqliteSql.TxImmediate (fn _ =>
             (Sqlite.exec (db, "UPDATE t SET bal = bal + 100 WHERE k <= 4");
              Sqlite.execParams (db, "INSERT INTO t VALUES (50, 500, ?)",
                [SqliteValue.Text (repeatStr ("X", 700))]);
              Sqlite.exec (db, "INSERT INTO t VALUES (51, 510, 'wal_row')"))),
         SOME "wal_commit")

      (* E. WAL checkpoint *)
      val () = runSweepScenario
        ("powercut-wal-checkpoint",
         "/sim/pc_wal_ckpt.db",
         true,
         fn db =>
           (Sqlite.exec (db, "PRAGMA page_size = 512");
            Sqlite.exec (db, "CREATE TABLE t(k INTEGER PRIMARY KEY, bal INTEGER, payload TEXT)");
            Sqlite.exec (db, "PRAGMA journal_mode = WAL");
            Sqlite.exec (db, "PRAGMA synchronous = FULL");
            Sqlite.exec (db, "PRAGMA wal_autocheckpoint = 0");
            Sqlite.exec (db, "INSERT INTO t VALUES (1, 10, 'init')");
            Sqlite.exec (db, "PRAGMA wal_checkpoint(TRUNCATE)");
            Sqlite.withTransaction db SqliteSql.TxImmediate (fn _ =>
              (Sqlite.execParams (db, "INSERT INTO t VALUES (2, 20, ?)",
                 [SqliteValue.Text (repeatStr ("C", 600))]);
               Sqlite.exec (db, "UPDATE t SET bal = 99 WHERE k = 1")));
            Sqlite.exec (db, "INSERT INTO t VALUES (3, 30, 'wal_tx2')")),
         fn db => Sqlite.exec (db, "PRAGMA wal_checkpoint(TRUNCATE)"),
         SOME "wal_ckpt")

      (* F. High-volume randomized multi-tx crash + fault sweep so total >= 5,000 *)
      val () =
        let
          fun runCycle (cycleSeed : int) : unit =
            let
              val isWal = (cycleSeed mod 2 = 1)
              val mode =
                case cycleSeed mod 4 of
                  0 => CrashClean
                | 1 => CrashReorder
                | 2 => CrashTornReorder
                | _ => CrashTornOnly
              val seedW = Word64.fromInt (50000 + cycleSeed)
              val (env, v) = SqliteVfs.simVfs (makeCfg (seedW, CrashClean, NONE, NONE))
              val path = "/sim/hi_vol_" ^ Int.toString cycleSeed ^ ".db"
              val pCfg : SqlitePager.pager_config =
                {vfs = v,
                 path = path,
                 readOnly = false,
                 create = true,
                 pageSize = 512,
                 cachePages = 8,
                 journalMode = if isWal then SqlitePager.JournalWal else SqlitePager.JournalDelete,
                 synchronous = SqlitePager.SyncFull,
                 lockingMode = SqlitePager.LockingNormal,
                 walAutoCheckpoint = 0,
                 busyTimeoutMs = 0}
              val p0 = SqlitePager.openPager pCfg
              val () = SqlitePager.beginWrite p0
              val _ = SqlitePager.allocatePage p0
              val _ = SqlitePager.allocatePage p0
              val hdr0 = SqliteFormat.defaultHeader {pageSize = 512, encoding = SqliteValue.Utf8}
              val hdr : SqliteFormat.db_header =
                {pageSize = 512,
                 writeVersion = if isWal then 2 else 1,
                 readVersion = if isWal then 2 else 1,
                 reservedSpace = 0,
                 maxEmbeddedPayloadFrac = 64,
                 minEmbeddedPayloadFrac = 32,
                 leafPayloadFrac = 32,
                 fileChangeCounter = 0w1,
                 databaseSizePages = 0w2,
                 firstFreelistTrunk = 0w0,
                 totalFreelistPages = 0w0,
                 schemaCookie = 0w1,
                 schemaFormat = 0w4,
                 defaultCacheSize = 0,
                 largestRootPage = 0w0,
                 textEncoding = SqliteValue.Utf8,
                 userVersion = 1,
                 incrementalVacuum = 0w0,
                 applicationId = 777,
                 versionValidFor = 0w1,
                 sqliteVersionNumber = #sqliteVersionNumber hdr0}
              val hBytes = SqliteFormat.encodeDbHeader hdr
              val pg1Init = Word8Vector.tabulate (512, fn i =>
                if i < 100 then Word8Vector.sub (hBytes, i)
                else if i = 100 then 0wx0D
                else if i = 105 then 0wx02
                else if i = 106 then 0wx00
                else 0w0)
              val pg2Init = Word8Vector.tabulate (512, fn i => Word8.fromInt ((i + 1) mod 251))
              val () = SqlitePager.writePage (p0, 0w1, pg1Init)
              val () = SqlitePager.writePage (p0, 0w2, pg2Init)
              val () = SqlitePager.commit p0
              val stInit = SqliteVfs.simStats env

              (* Now run multiple write transactions injecting write/sync failures + power cuts *)
              fun stepLoop (stepIdx : int, expectedPg2 : Word8Vector.vector, expectedVer : Int32.int) : unit =
                if stepIdx >= 10 then
                  SqlitePager.closePager p0
                else
                  let
                    val curStats = SqliteVfs.simStats env
                    val nextVer = Int32.fromInt (stepIdx + 2)
                    val nextPg2 = Word8Vector.tabulate (512, fn i => Word8.fromInt ((i + stepIdx + 2) mod 251))
                    val cutAfterW =
                      if stepIdx mod 3 = 0 then NONE
                      else SOME (#writes curStats + 1 + (cycleSeed + stepIdx) mod 3)
                    val cutAfterS =
                      if stepIdx mod 3 = 1 then SOME (#syncs curStats)
                      else NONE
                    val () = SqliteVfs.simSetConfig (env, makeCfg (seedW, mode, cutAfterW, cutAfterS))
                    val txOk =
                      (SqlitePager.beginWrite p0;
                       let
                         val h = SqlitePager.dbHeader p0
                         val hNew : SqliteFormat.db_header =
                           {pageSize = #pageSize h, writeVersion = #writeVersion h, readVersion = #readVersion h,
                            reservedSpace = #reservedSpace h, maxEmbeddedPayloadFrac = #maxEmbeddedPayloadFrac h,
                            minEmbeddedPayloadFrac = #minEmbeddedPayloadFrac h, leafPayloadFrac = #leafPayloadFrac h,
                            fileChangeCounter = #fileChangeCounter h, databaseSizePages = #databaseSizePages h,
                            firstFreelistTrunk = #firstFreelistTrunk h, totalFreelistPages = #totalFreelistPages h,
                            schemaCookie = #schemaCookie h, schemaFormat = #schemaFormat h,
                            defaultCacheSize = #defaultCacheSize h, largestRootPage = #largestRootPage h,
                            textEncoding = #textEncoding h, userVersion = nextVer,
                            incrementalVacuum = #incrementalVacuum h, applicationId = #applicationId h,
                            versionValidFor = #versionValidFor h, sqliteVersionNumber = #sqliteVersionNumber h}
                       in
                         SqlitePager.setDbHeader (p0, hNew);
                         SqlitePager.writePage (p0, 0w2, nextPg2);
                         SqlitePager.commit p0;
                         true
                       end)
                      handle SqlitePager.PagerError _ => false
                           | SqliteVfs.VfsError _ => false
                    val () = SqliteVfs.simPowerCut env
                    val () = totalPowerCutsAndFaults := !totalPowerCutsAndFaults + 1
                    val () = SqliteVfs.simSetConfig (env, makeCfg (seedW, CrashClean, NONE, NONE))
                    val pRec = SqlitePager.openPager pCfg
                    val () = SqlitePager.beginRead pRec
                    val gotVer = #userVersion (SqlitePager.dbHeader pRec)
                    val gotPg2 = SqlitePager.getPage (pRec, 0w2)
                    val () = SqlitePager.endRead pRec
                    val () =
                      if txOk then
                        if gotVer <> nextVer orelse gotPg2 <> nextPg2 then
                          check ("hi-vol post-commit durability", false)
                        else ()
                      else if (gotVer = expectedVer andalso gotPg2 = expectedPg2)
                              orelse (gotVer = nextVer andalso gotPg2 = nextPg2) then ()
                      else check ("hi-vol atomicity", false)
                  in
                    SqlitePager.closePager pRec;
                    (* Reopen for next step if needed *)
                    if stepIdx + 1 >= 10 then ()
                    else
                      let
                        val pNext = SqlitePager.openPager pCfg
                        val _ = stInit
                      in
                        SqlitePager.closePager pNext
                      end
                  end
              (* Drive 10 consecutive crash cycles reusing fresh handle per cycle *)
              fun multiCrash (stepIdx : int, curPg2 : Word8Vector.vector, curVer : Int32.int) : unit =
                if stepIdx >= 10 then ()
                else
                  let
                    val p = SqlitePager.openPager pCfg
                    val curStats = SqliteVfs.simStats env
                    val nextVer = Int32.fromInt (stepIdx + 2)
                    val nextPg2 = Word8Vector.tabulate (512, fn i => Word8.fromInt ((i + stepIdx + 2) mod 251))
                    val cutW =
                      if stepIdx mod 4 = 3 then NONE
                      else SOME (#writes curStats + (cycleSeed + stepIdx) mod 4)
                    val cutS =
                      if stepIdx mod 4 = 2 then SOME (#syncs curStats)
                      else NONE
                    val () = SqliteVfs.simSetConfig (env, makeCfg (seedW, mode, cutW, cutS))
                    val txOk =
                      (SqlitePager.beginWrite p;
                       let
                         val h = SqlitePager.dbHeader p
                         val hNew : SqliteFormat.db_header =
                           {pageSize = #pageSize h, writeVersion = #writeVersion h, readVersion = #readVersion h,
                            reservedSpace = #reservedSpace h, maxEmbeddedPayloadFrac = #maxEmbeddedPayloadFrac h,
                            minEmbeddedPayloadFrac = #minEmbeddedPayloadFrac h, leafPayloadFrac = #leafPayloadFrac h,
                            fileChangeCounter = #fileChangeCounter h, databaseSizePages = #databaseSizePages h,
                            firstFreelistTrunk = #firstFreelistTrunk h, totalFreelistPages = #totalFreelistPages h,
                            schemaCookie = #schemaCookie h, schemaFormat = #schemaFormat h,
                            defaultCacheSize = #defaultCacheSize h, largestRootPage = #largestRootPage h,
                            textEncoding = #textEncoding h, userVersion = nextVer,
                            incrementalVacuum = #incrementalVacuum h, applicationId = #applicationId h,
                            versionValidFor = #versionValidFor h, sqliteVersionNumber = #sqliteVersionNumber h}
                       in
                         SqlitePager.setDbHeader (p, hNew);
                         SqlitePager.writePage (p, 0w2, nextPg2);
                         SqlitePager.commit p;
                         true
                       end)
                      handle SqlitePager.PagerError _ => false
                           | SqliteVfs.VfsError _ => false
                    val () = SqliteVfs.simPowerCut env
                    val () = totalPowerCutsAndFaults := !totalPowerCutsAndFaults + 1
                    val () = SqliteVfs.simSetConfig (env, makeCfg (seedW, CrashClean, NONE, NONE))
                    val pRec = SqlitePager.openPager pCfg
                    val () = SqlitePager.beginRead pRec
                    val gotVer = #userVersion (SqlitePager.dbHeader pRec)
                    val gotPg2 = SqlitePager.getPage (pRec, 0w2)
                    val () = SqlitePager.endRead pRec
                    val () =
                      if isWal andalso stepIdx mod 3 = 0 then
                        ignore (SqlitePager.checkpoint (pRec, SqlitePager.CheckpointPassive))
                      else ()
                    val () = SqlitePager.closePager pRec
                    val () =
                      if txOk then
                        if gotVer <> nextVer orelse gotPg2 <> nextPg2 then
                          check ("hi-vol durability", false)
                        else ()
                      else if (gotVer = curVer andalso gotPg2 = curPg2)
                              orelse (gotVer = nextVer andalso gotPg2 = nextPg2) then ()
                      else check ("hi-vol atomicity", false)
                  in
                    multiCrash (stepIdx + 1, gotPg2, gotVer)
                  end
            in
              SqlitePager.closePager p0;
              multiCrash (0, pg2Init, 1);
              let val _ = stepLoop in () end
            end

          fun cycleLoop i =
            if i >= 500 then ()
            else (runCycle i; cycleLoop (i + 1))
        in
          cycleLoop 0
        end

      val () = check ("total simulated power cuts/fault injections >= 5000 (got "
                      ^ Int.toString (!totalPowerCutsAndFaults) ^ ")",
                      !totalPowerCutsAndFaults >= 5000)
    in
      ()
    end

  (* ====================================================================== *)
  (* Suite 2: I/O Error & Space Exhaustion Injection                        *)
  (* ====================================================================== *)

  fun testIoErrorAndSpaceExhaustion () =
    let
      val faultCount = ref 0

      fun runFaultSweep (label : string, isWal : bool, setupSql : string, targetFn : Sqlite.db -> unit, verifyStateFn : Sqlite.db -> string) : unit =
        let
          val path = "/sim/iofault_" ^ label ^ ".db"
          (* Measure write/sync/size envelope *)
          val (env0, v0) = SqliteVfs.simVfs (SqliteVfs.defaultSimConfig 0w2001)
          val db0 = Sqlite.openWith (path, simOpenOpts (v0, 16, 0))
          val () = Sqlite.exec (db0, "PRAGMA page_size = 512")
          val () = Sqlite.exec (db0, setupSql)
          val () = if isWal then Sqlite.exec (db0, "PRAGMA journal_mode = WAL") else ()
          val stPre = SqliteVfs.simStats env0
          val preSnap = verifyStateFn db0
          val () = targetFn db0
          val stPost = SqliteVfs.simStats env0
          val postSnap = verifyStateFn db0
          val () = Sqlite.close db0
          val nw = #writes stPost - #writes stPre
          val ns = #syncs stPost - #syncs stPre

          fun testOne (cfgFn : SqliteVfs.sim_stats * Position.int -> SqliteVfs.sim_config) : unit =
            let
              val (env, v) = SqliteVfs.simVfs (SqliteVfs.defaultSimConfig 0w2002)
              val db = Sqlite.openWith (path, simOpenOpts (v, 16, 0))
              val () = Sqlite.exec (db, "PRAGMA page_size = 512")
              val () = Sqlite.exec (db, setupSql)
              val () = if isWal then Sqlite.exec (db, "PRAGMA journal_mode = WAL") else ()
              val st = SqliteVfs.simStats env
              val curBytes =
                List.foldl (fn ((_, vec), acc) => Position.+ (acc, Position.fromInt (Word8Vector.length vec)))
                  (Position.fromInt 0) (SqliteVfs.simSnapshotDisk env)
              val () = SqliteVfs.simSetConfig (env, cfgFn (st, curBytes))
              val okOrCleanErr =
                (targetFn db; true)
                handle Sqlite.SqliteError _ => true
              val () = check (label ^ " caught clean SqliteError (no Subscript/Overflow)", okOrCleanErr)
              val () = faultCount := !faultCount + #injectedFaults (SqliteVfs.simStats env)
              val () = SqliteVfs.simSetConfig (env, SqliteVfs.defaultSimConfig 0w2002)
              val () = Sqlite.close db

              (* Verify zero leaked locks and intact pre/post state on a fresh connection *)
              val db2 = Sqlite.openWith (path, simOpenOpts (v, 16, 0))
              val ic = integrityOk db2
              val curSnap = verifyStateFn db2
              val () = check (label ^ " integrity_check=ok after fault", ic)
              val () = check (label ^ " clean state (pre or post)", curSnap = preSnap orelse curSnap = postSnap)
              (* Ensure a second connection can immediately acquire write lock *)
              val () = Sqlite.exec (db2, "CREATE TABLE IF NOT EXISTS lock_probe(x INTEGER)")
              val () = Sqlite.exec (db2, "INSERT INTO lock_probe VALUES (1)")
              val () = Sqlite.close db2
            in
              ()
            end

          fun sweepW k =
            if k >= nw then ()
            else
              (testOne (fn (st, _) =>
                 {seed = 0w2002, sectorSize = 512,
                  failAfterWrites = SOME (#writes st + k), failAfterSyncs = NONE,
                  ioErrorRatePpm = 0, shortReadRatePpm = 0, enospcLimitBytes = NONE,
                  tearSectorOnCrash = false, reorderUnflushed = false});
               sweepW (k + 1))

          fun sweepS k =
            if k >= ns then ()
            else
              (testOne (fn (st, _) =>
                 {seed = 0w2002, sectorSize = 512,
                  failAfterWrites = NONE, failAfterSyncs = SOME (#syncs st + k),
                  ioErrorRatePpm = 0, shortReadRatePpm = 0, enospcLimitBytes = NONE,
                  tearSectorOnCrash = false, reorderUnflushed = false});
               sweepS (k + 1))
        in
          sweepW 0;
          sweepS 0;
          (* ENOSPC tight bounds *)
          List.app (fn extra =>
            testOne (fn (_, curB) =>
              {seed = 0w2003, sectorSize = 512,
               failAfterWrites = NONE, failAfterSyncs = NONE,
               ioErrorRatePpm = 0, shortReadRatePpm = 0,
               enospcLimitBytes = SOME (Position.+ (curB, Position.fromInt extra)),
               tearSectorOnCrash = false, reorderUnflushed = false})) [256, 1024, 2048];
          (* Short-read and random I/O error probability sweeps *)
          List.app (fn (ioPpm, srPpm, sd) =>
            testOne (fn _ =>
              {seed = sd, sectorSize = 512,
               failAfterWrites = NONE, failAfterSyncs = NONE,
               ioErrorRatePpm = ioPpm, shortReadRatePpm = srPpm, enospcLimitBytes = NONE,
               tearSectorOnCrash = false, reorderUnflushed = false}))
            [(250000, 0, 0w301), (0, 250000, 0w302), (150000, 150000, 0w303)]
        end

      fun countState (tbl : string) (db : Sqlite.db) : string =
        let
          val rows = Sqlite.query (db, "SELECT count(*) FROM " ^ tbl, [])
        in
          case rows of
            r :: _ => Int64.toString (Sqlite.colInt64 (r, 0))
          | [] => "0"
        end
        handle Sqlite.SqliteError _ => "absent"
    in
      (* 1. DDL *)
      runFaultSweep ("ddl", false,
        "CREATE TABLE base(id INTEGER PRIMARY KEY, x TEXT); INSERT INTO base VALUES (1, 'a');",
        fn db => Sqlite.exec (db, "CREATE TABLE ddl_t(id INTEGER PRIMARY KEY, name TEXT); CREATE INDEX idx_ddl ON ddl_t(name);"),
        countState "ddl_t");

      (* 2. DML *)
      runFaultSweep ("dml", false,
        "CREATE TABLE items(id INTEGER PRIMARY KEY, v TEXT); INSERT INTO items VALUES (1, 'one'), (2, 'two');",
        fn db => Sqlite.withTransaction db SqliteSql.TxImmediate (fn _ =>
          (Sqlite.exec (db, "INSERT INTO items VALUES (3, 'three'), (4, 'four')");
           Sqlite.exec (db, "UPDATE items SET v = 'ONE' WHERE id = 1");
           Sqlite.exec (db, "DELETE FROM items WHERE id = 2"))),
        fn db =>
          String.concatWith ","
            (List.map (fn r => Int64.toString (Sqlite.colInt64 (r, 0)) ^ ":" ^ Sqlite.colText (r, 1))
               (Sqlite.query (db, "SELECT id, v FROM items ORDER BY id", []))));

      (* 3. VACUUM *)
      runFaultSweep ("vacuum", false,
        "CREATE TABLE vac(id INTEGER PRIMARY KEY, pad TEXT); "
        ^ "INSERT INTO vac VALUES (1, '" ^ repeatStr ("a", 300) ^ "'), (2, '" ^ repeatStr ("b", 300) ^ "'); "
        ^ "DELETE FROM vac WHERE id = 1;",
        fn db => Sqlite.exec (db, "VACUUM"),
        countState "vac");

      (* 4. WAL checkpoint *)
      runFaultSweep ("wal-ckpt", true,
        "CREATE TABLE w(id INTEGER PRIMARY KEY, v INT); INSERT INTO w VALUES (1, 10), (2, 20);",
        fn db => Sqlite.exec (db, "PRAGMA wal_checkpoint(TRUNCATE)"),
        countState "w");

      (* 5. FTS5 *)
      runFaultSweep ("fts5", false,
        "CREATE VIRTUAL TABLE ft USING fts5(title, body); "
        ^ "INSERT INTO ft(rowid, title, body) VALUES (1, 'hello', 'world');",
        fn db =>
          Sqlite.withTransaction db SqliteSql.TxImmediate (fn _ =>
            (Sqlite.exec (db, "INSERT INTO ft(rowid, title, body) VALUES (2, 'rune', 'sqlite simulation')");
             Sqlite.exec (db, "DELETE FROM ft WHERE rowid = 1"))),
        fn db => Int.toString (List.length (Sqlite.query (db, "SELECT rowid FROM ft ORDER BY rowid", []))));

      (* 6. R*Tree *)
      runFaultSweep ("rtree", false,
        "CREATE VIRTUAL TABLE rt USING rtree(id, x0, x1, y0, y1); "
        ^ "INSERT INTO rt VALUES (1, 0, 10, 0, 10);",
        fn db =>
          (Sqlite.exec (db, "INSERT INTO rt VALUES (2, 5, 15, 5, 15)");
           Sqlite.exec (db, "UPDATE rt SET x0 = 1, x1 = 11 WHERE id = 1")),
        fn db => Int.toString (List.length (Sqlite.query (db, "SELECT id FROM rt ORDER BY id", []))));

      check ("injected I/O & ENOSPC faults > 0 (got " ^ Int.toString (!faultCount) ^ ")", !faultCount > 0)
    end

  (* ====================================================================== *)
  (* Suite 3: Multi-Connection Interleaving & Strict Serializability Oracle *)
  (* ====================================================================== *)

  datatype tx_op =
      OpRead of int list
    | OpTransfer of {src : int, dst : int, amt : int, pre : int list option, post : int list}

  type committed_tx =
    {id : int,
     invTime : int,
     respTime : int,
     txOp : tx_op}

  fun applyTxOp (state : int list, opKind : tx_op) : int list option =
    case opKind of
      OpRead obs =>
        if state = obs then SOME state else NONE
    | OpTransfer {src, dst, amt, pre, post} =>
        let
          val preOk =
            case pre of
              NONE => true
            | SOME p => state = p
        in
          if not preOk then NONE
          else
            let
              val arr = Array.fromList state
              val () = Array.update (arr, src, Array.sub (arr, src) - amt)
              val () = Array.update (arr, dst, Array.sub (arr, dst) + amt)
              val nextState = Array.foldr (op ::) [] arr
            in
              if nextState = post then SOME nextState else NONE
            end
        end

  (* Wing-Gong / Jepsen Strict Serializability Checker:
     A history is strictly serializable iff there exists a permutation of all
     committed transactions that:
       1. Respects real-time ordering: if respTime(A) < invTime(B), A must appear
          before B in the serial order.
       2. Every step matches sequential state transitions from initState. *)
  fun findStrictSerialOrder (initState : int list, txs : committed_tx list) : int list option =
    let
      val n = List.length txs
      val txArr = Vector.fromList txs
      val used = Array.array (n, false)

      fun canRunNow (idx : int) : bool =
        let
          val inv = #invTime (Vector.sub (txArr, idx))
          fun checkOther j =
            if j >= n then true
            else if not (Array.sub (used, j)) andalso #respTime (Vector.sub (txArr, j)) < inv then
              false
            else checkOther (j + 1)
        in
          checkOther 0
        end

      fun dfs (rem : int, curState : int list, accRev : int list) : int list option =
        if rem = 0 then SOME (List.rev accRev)
        else
          let
            fun tryIdx i =
              if i >= n then NONE
              else if Array.sub (used, i) orelse not (canRunNow i) then tryIdx (i + 1)
              else
                let
                  val tx = Vector.sub (txArr, i)
                in
                  case applyTxOp (curState, #txOp tx) of
                    NONE => tryIdx (i + 1)
                  | SOME nextState =>
                      (Array.update (used, i, true);
                       case dfs (rem - 1, nextState, #id tx :: accRev) of
                         SOME sol => SOME sol
                       | NONE => (Array.update (used, i, false); tryIdx (i + 1)))
                end
          in
            tryIdx 0
          end
    in
      dfs (n, initState, [])
    end

  (* Automatic counterexample shrinker:
     Given a failing list of transactions (or operation schedule), greedily
     removes subsets via binary/delta-debugging until minimal failing subset remains. *)
  fun shrinkCounterexample (isFailing : 'a list -> bool, xs : 'a list) : 'a list =
    let
      fun ddmin (cur : 'a list, gran : int) : 'a list =
        let
          val len = List.length cur
        in
          if len <= 1 then cur
          else
            let
              val chunkSz = Int.max (1, len div gran)
              fun tryRemove (pos : int) : 'a list option =
                if pos >= len then NONE
                else
                  let
                    val cand =
                      List.take (cur, pos)
                      @ (if pos + chunkSz >= len then [] else List.drop (cur, pos + chunkSz))
                  in
                    if not (List.null cand) andalso isFailing cand then SOME cand
                    else tryRemove (pos + chunkSz)
                  end
            in
              case tryRemove 0 of
                SOME smaller => ddmin (smaller, Int.min (gran, List.length smaller))
              | NONE =>
                  if gran >= len then cur
                  else ddmin (cur, Int.min (len, gran * 2))
            end
        end
    in
      ddmin (xs, 2)
    end

  datatype worker_phase =
      PhIdle
    | PhInTx of {txKind : SqliteSql.tx_kind, invTime : int, isWrite : bool,
                 pre : int list option, didSavepoint : bool, src : int, dst : int, amt : int}

  fun readAccounts (db : Sqlite.db) : int list =
    List.map (fn r => Sqlite.colInt (r, 0))
      (Sqlite.query (db, "SELECT bal FROM accounts ORDER BY id", []))

  fun runInterleavingSeed (seed : Word64.word, nConns : int, isWal : bool, nSteps : int) : unit =
    let
      val (_, v) = SqliteVfs.simVfs (SqliteVfs.defaultSimConfig seed)
      val path = "/sim/interleave_" ^ Word64.toString seed ^ ".db"
      val opts = simOpenOpts (v, 16, 0)
      val setupDb = Sqlite.openWith (path, opts)
      val () = Sqlite.exec (setupDb, "PRAGMA page_size = 512")
      val () = Sqlite.exec (setupDb, "CREATE TABLE accounts(id INTEGER PRIMARY KEY, bal INTEGER)")
      val () = if isWal then Sqlite.exec (setupDb, "PRAGMA journal_mode = WAL") else ()
      val () = Sqlite.exec (setupDb, "PRAGMA synchronous = FULL")
      val () = Sqlite.exec (setupDb, "INSERT INTO accounts VALUES (0, 1000), (1, 1000), (2, 1000), (3, 1000)")
      val () = Sqlite.close setupDb

      val conns = Array.tabulate (nConns, fn _ => Sqlite.openWith (path, opts))
      val phases = Array.array (nConns, PhIdle)
      val genRef = ref (Random.fromSeed seed)
      val clockRef = ref 1
      val nextTxId = ref 1
      val committedRev : committed_tx list ref = ref []

      fun randBelow (b : int) : int =
        let
          val (w, g') = Random.below (Word64.fromInt b) (!genRef)
          val () = genRef := g'
        in
          Word64.toInt w
        end

      fun nextTick () : int =
        let val t = !clockRef
        in clockRef := t + 1; t
        end

      fun abortWorker (wIdx : int) : unit =
        let val db = Array.sub (conns, wIdx)
        in
          if Sqlite.inTransaction db then
            (Sqlite.exec (db, "ROLLBACK") handle Sqlite.SqliteError _ => ())
          else ();
          Array.update (phases, wIdx, PhIdle)
        end

      fun stepWorker (wIdx : int) : unit =
        let
          val db = Array.sub (conns, wIdx)
        in
          case Array.sub (phases, wIdx) of
            PhIdle =>
              let
                val tk =
                  case randBelow 3 of
                    0 => SqliteSql.TxDeferred
                  | 1 => SqliteSql.TxImmediate
                  | _ => SqliteSql.TxExclusive
                val beginSql =
                  case tk of
                    SqliteSql.TxDeferred => "BEGIN DEFERRED"
                  | SqliteSql.TxImmediate => "BEGIN IMMEDIATE"
                  | SqliteSql.TxExclusive => "BEGIN EXCLUSIVE"
                val tInv = nextTick ()
                val isW = (randBelow 10 < 7)
                val s = randBelow 4
                val d = (s + 1 + randBelow 3) mod 4
                val amt = 1 + randBelow 50
              in
                (Sqlite.exec (db, beginSql);
                 Array.update (phases, wIdx,
                   PhInTx {txKind = tk, invTime = tInv, isWrite = isW, pre = NONE,
                           didSavepoint = false, src = s, dst = d, amt = amt}))
                handle Sqlite.SqliteError _ => abortWorker wIdx
              end
          | PhInTx st =>
              if not (#isWrite st) then
                let
                  val obs = readAccounts db
                  val () = check ("interleave read-only sum = 4000",
                    List.foldl (op +) 0 obs = 4000)
                  val () = Sqlite.exec (db, "COMMIT")
                  val tResp = nextTick ()
                  val tid = !nextTxId
                  val () = nextTxId := tid + 1
                in
                  committedRev :=
                    {id = tid, invTime = #invTime st, respTime = tResp, txOp = OpRead obs}
                    :: !committedRev;
                  Array.update (phases, wIdx, PhIdle)
                end
                handle Sqlite.SqliteError _ => abortWorker wIdx
              else
                case (#txKind st, #pre st) of
                  (SqliteSql.TxDeferred, NONE) =>
                    ((Sqlite.execParams (db, "UPDATE accounts SET bal = bal - ? WHERE id = ?",
                        [SqliteValue.Int (Int64.fromInt (#amt st)),
                         SqliteValue.Int (Int64.fromInt (#src st))]);
                      Sqlite.execParams (db, "UPDATE accounts SET bal = bal + ? WHERE id = ?",
                        [SqliteValue.Int (Int64.fromInt (#amt st)),
                         SqliteValue.Int (Int64.fromInt (#dst st))]);
                      let
                        val postObs = readAccounts db
                        val () = check ("interleave deferred post sum = 4000",
                          List.foldl (op +) 0 postObs = 4000)
                        val () = Sqlite.exec (db, "COMMIT")
                        val tResp = nextTick ()
                        val tid = !nextTxId
                        val () = nextTxId := tid + 1
                      in
                        committedRev :=
                          {id = tid, invTime = #invTime st, respTime = tResp,
                           txOp = OpTransfer {src = #src st, dst = #dst st, amt = #amt st,
                                              pre = NONE, post = postObs}}
                          :: !committedRev;
                        Array.update (phases, wIdx, PhIdle)
                      end)
                     handle Sqlite.SqliteError _ => abortWorker wIdx)
                | (_, NONE) =>
                    (let
                       val preObs = readAccounts db
                       val () = check ("interleave pre sum = 4000",
                         List.foldl (op +) 0 preObs = 4000)
                     in
                       Array.update (phases, wIdx,
                         PhInTx {txKind = #txKind st, invTime = #invTime st, isWrite = true,
                                 pre = SOME preObs, didSavepoint = #didSavepoint st,
                                 src = #src st, dst = #dst st, amt = #amt st})
                     end
                     handle Sqlite.SqliteError _ => abortWorker wIdx)
                | (_, SOME preObs) =>
                    if not (#didSavepoint st) andalso randBelow 4 = 0 then
                      ((Sqlite.exec (db, "SAVEPOINT sp_tmp");
                        Sqlite.execParams (db, "UPDATE accounts SET bal = bal - 999 WHERE id = ?",
                          [SqliteValue.Int (Int64.fromInt (#src st))]);
                        Sqlite.exec (db, "ROLLBACK TO sp_tmp");
                        Sqlite.exec (db, "RELEASE sp_tmp");
                        Array.update (phases, wIdx,
                          PhInTx {txKind = #txKind st, invTime = #invTime st, isWrite = true,
                                  pre = SOME preObs, didSavepoint = true,
                                  src = #src st, dst = #dst st, amt = #amt st}))
                       handle Sqlite.SqliteError _ => abortWorker wIdx)
                    else
                      ((Sqlite.execParams (db, "UPDATE accounts SET bal = bal - ? WHERE id = ?",
                          [SqliteValue.Int (Int64.fromInt (#amt st)),
                           SqliteValue.Int (Int64.fromInt (#src st))]);
                        Sqlite.execParams (db, "UPDATE accounts SET bal = bal + ? WHERE id = ?",
                          [SqliteValue.Int (Int64.fromInt (#amt st)),
                           SqliteValue.Int (Int64.fromInt (#dst st))]);
                        let
                          val postObs = readAccounts db
                          val () = check ("interleave post sum = 4000",
                            List.foldl (op +) 0 postObs = 4000)
                          val () = Sqlite.exec (db, "COMMIT")
                          val tResp = nextTick ()
                          val tid = !nextTxId
                          val () = nextTxId := tid + 1
                        in
                          committedRev :=
                            {id = tid, invTime = #invTime st, respTime = tResp,
                             txOp = OpTransfer {src = #src st, dst = #dst st, amt = #amt st,
                                                pre = SOME preObs, post = postObs}}
                            :: !committedRev;
                          Array.update (phases, wIdx, PhIdle);
                          if isWal andalso randBelow 6 = 0 then
                            (ignore (Sqlite.exec (db, "PRAGMA wal_checkpoint(PASSIVE)"))
                             handle Sqlite.SqliteError _ => ())
                          else ()
                        end)
                       handle Sqlite.SqliteError _ => abortWorker wIdx)
        end

      fun runSteps k =
        if k >= nSteps then ()
        else (stepWorker (randBelow nConns); runSteps (k + 1))

      val () = runSteps 0
      val () = Array.appi (fn (i, _) => abortWorker i) phases
      val () = Array.app Sqlite.close conns

      val checkDb = Sqlite.openWith (path, opts)
      val finalObs = readAccounts checkDb
      val () = check ("interleave final integrity_check = ok", integrityOk checkDb)
      val () = check ("interleave final sum = 4000", List.foldl (op +) 0 finalObs = 4000)
      val () = Sqlite.close checkDb

      val history = List.rev (!committedRev)
      val serOpt = findStrictSerialOrder ([1000, 1000, 1000, 1000], history)
    in
      check ("strict serializability holds (seed=" ^ Word64.toString seed
             ^ ", conns=" ^ Int.toString nConns
             ^ ", wal=" ^ Bool.toString isWal
             ^ ", committed=" ^ Int.toString (List.length history) ^ ")",
             Option.isSome serOpt)
    end

  fun testMultiConnectionStrictSerializability () =
    let
      (* 1. Verify the oracle + automatic shrinker on a planted non-serializable history *)
      val plantedBad : committed_tx list =
        [{id = 1, invTime = 1, respTime = 3,
          txOp = OpTransfer {src = 0, dst = 1, amt = 100,
                             pre = SOME [1000, 1000, 1000, 1000],
                             post = [900, 1100, 1000, 1000]}},
         {id = 2, invTime = 2, respTime = 4,
          txOp = OpRead [1000, 1000, 1000, 1000]},
         (* T3 starts strictly after T1 finished (invTime=5 > respTime=3),
            yet reads stale [1000, 1000, 1000, 1000] -> violates strict serializability *)
         {id = 3, invTime = 5, respTime = 6,
          txOp = OpRead [1000, 1000, 1000, 1000]}]
      val () = check ("oracle rejects planted stale-read history",
        not (Option.isSome (findStrictSerialOrder ([1000, 1000, 1000, 1000], plantedBad))))
      val shrunk = shrinkCounterexample
        (fn h => not (Option.isSome (findStrictSerialOrder ([1000, 1000, 1000, 1000], h))),
         plantedBad)
      val () = check ("shrinker reduces 3-tx bad history to minimal 2-tx witness",
        List.length shrunk = 2)

      (* 2. Run 2..5 connections concurrently across DELETE and WAL modes *)
      val configs =
        [(0w7001, 2, false, 60),
         (0w7002, 3, false, 80),
         (0w7003, 4, false, 80),
         (0w7004, 5, false, 90),
         (0w7005, 2, true, 60),
         (0w7006, 3, true, 80),
         (0w7007, 4, true, 80),
         (0w7008, 5, true, 90)]
    in
      List.app runInterleavingSeed configs
    end

  (* ====================================================================== *)
  (* Suite 4: Corrupt-Database Fuzzer                                       *)
  (* ====================================================================== *)

  fun testCorruptDatabaseFuzzer () =
    let
      (* Build baseline Rollback and WAL snapshots on SimVfs *)
      val (envRb, vRb) = SqliteVfs.simVfs (SqliteVfs.defaultSimConfig 0w8001)
      val pRb = "/sim/fuzz_base.db"
      val dbRb = Sqlite.openWith (pRb, simOpenOpts (vRb, 16, 0))
      val () = Sqlite.exec (dbRb, "PRAGMA page_size = 512")
      val () = Sqlite.exec (dbRb, "CREATE TABLE t(k INTEGER PRIMARY KEY, v TEXT)")
      val () = Sqlite.execParams (dbRb, "INSERT INTO t VALUES (1, 'alpha'), (2, ?)",
        [SqliteValue.Text (repeatStr ("Z", 900))])
      val () = Sqlite.exec (dbRb, "INSERT INTO t VALUES (3, 'gamma')")
      val () = Sqlite.exec (dbRb, "DELETE FROM t WHERE k = 1")
      val () = Sqlite.close dbRb
      val baseRbSnap = SqliteVfs.simSnapshotDisk envRb

      val (envWal, vWal) = SqliteVfs.simVfs (SqliteVfs.defaultSimConfig 0w8002)
      val pWal = "/sim/fuzz_wal.db"
      val dbWal = Sqlite.openWith (pWal, simOpenOpts (vWal, 16, 0))
      val () = Sqlite.exec (dbWal, "PRAGMA page_size = 512")
      val () = Sqlite.exec (dbWal, "CREATE TABLE t(k INTEGER PRIMARY KEY, v TEXT)")
      val () = Sqlite.exec (dbWal, "PRAGMA journal_mode = WAL")
      val () = Sqlite.exec (dbWal, "PRAGMA wal_autocheckpoint = 0")
      val () = Sqlite.exec (dbWal, "INSERT INTO t VALUES (1, 'one'), (2, 'two')")
      val walBaseSnap = SqliteVfs.simSnapshotDisk envWal
      val () = Sqlite.close dbWal

      fun loadFilesIntoSim (files : (string * Word8Vector.vector) list, sd : Word64.word) : SqliteVfs.vfs =
        let
          val (_, v) = SqliteVfs.simVfs (SqliteVfs.defaultSimConfig sd)
          val () =
            List.app (fn (path, bytes) =>
              let
                val f = SqliteVfs.openFile (v, path, [SqliteVfs.ReadWrite, SqliteVfs.Create, SqliteVfs.MainDb])
              in
                SqliteVfs.writeAt (f, Position.fromInt 0, bytes);
                SqliteVfs.sync (f, SqliteVfs.SyncFull);
                SqliteVfs.closeFile f
              end) files
        in
          v
        end

      fun mutateBytes (vec : Word8Vector.vector, edits : (int * Word8.word) list) : Word8Vector.vector =
        let
          val n = Word8Vector.length vec
          val arr = Word8Array.array (n, 0w0)
          val () = Word8Array.copyVec {src = vec, dst = arr, di = 0}
          val () =
            List.app (fn (off, b) =>
              if off >= 0 andalso off < n then Word8Array.update (arr, off, b) else ()) edits
        in
          Word8Array.vector arr
        end

      fun u16Edits (off : int, v : int) =
        [(off, Word8.fromInt ((v div 256) mod 256)), (off + 1, Word8.fromInt (v mod 256))]

      fun u32Edits (off : int, v : int) =
        [(off, Word8.fromInt ((v div 16777216) mod 256)),
         (off + 1, Word8.fromInt ((v div 65536) mod 256)),
         (off + 2, Word8.fromInt ((v div 256) mod 256)),
         (off + 3, Word8.fromInt (v mod 256))]

      fun exerciseCorruptVfs (v : SqliteVfs.vfs, path : string) : bool =
        let
          fun probe () =
            let
              val db = Sqlite.openWith (path, simOpenOpts (v, 16, 0))
            in
              ((ignore (Sqlite.query (db, "SELECT * FROM sqlite_schema", []));
                ignore (Sqlite.query (db, "SELECT * FROM t", []));
                ignore (Sqlite.query (db, "PRAGMA integrity_check", []));
                ignore (Sqlite.exec (db, "INSERT INTO t VALUES (999, 'fuzz')")))
               handle ex => (Sqlite.close db handle _ => (); raise ex));
              Sqlite.close db
            end
        in
          (probe (); true)
          handle Sqlite.SqliteError _ => true
               | _ => false
        end

      val rbBytes =
        case List.find (fn (p, _) => p = pRb) baseRbSnap of
          SOME (_, b) => b
        | NONE => raise Fail "missing fuzz_base.db"

      (* 1. Structured mutations targeting headers, varints, cell pointers, freeblocks, overflow, freelist *)
      val structuredCases : (string * Word8Vector.vector) list =
        [("bad-magic", mutateBytes (rbBytes, [(0, 0wx42), (1, 0wx41), (2, 0wx44)])),
         ("bad-page-size", mutateBytes (rbBytes, u16Edits (16, 123))),
         ("bad-payload-frac", mutateBytes (rbBytes, [(21, 0wx11), (22, 0wx99)])),
         ("huge-db-pages", mutateBytes (rbBytes, u32Edits (28, 999999))),
         ("bad-encoding", mutateBytes (rbBytes, u32Edits (56, 99))),
         ("bad-header-read-ver", mutateBytes (rbBytes, [(19, 0wx63)])),
         ("bad-page2-kind", mutateBytes (rbBytes, [(512, 0wx77)])),
         ("huge-cell-count", mutateBytes (rbBytes, u16Edits (515, 5000))),
         ("oob-cell-start", mutateBytes (rbBytes, u16Edits (517, 10))),
         ("oob-cell-ptr", mutateBytes (rbBytes, u16Edits (520, 600))),
         ("truncated-varint", mutateBytes (rbBytes,
           [(500, 0wx80), (501, 0wx80), (502, 0wx80), (503, 0wx80), (504, 0wx80)]
           @ u16Edits (520, 500))),
         ("overflow-oom-bomb", mutateBytes (rbBytes,
           u16Edits (515, 1) @ u16Edits (517, 200) @ u16Edits (520, 200)
           @ [(512 + 200, 0wx83), (512 + 201, 0wxE4), (512 + 202, 0wxBB),
              (512 + 203, 0wxDC), (512 + 204, 0wx27), (512 + 205, 0wx01)]
           @ u32Edits (512 + 206 + 39, 3))),
         ("btree-self-cycle", mutateBytes (rbBytes,
           [(512, 0wx05)] @ u16Edits (515, 0) @ u16Edits (517, 512) @ u32Edits (520, 2))),
         ("oob-interior-child", mutateBytes (rbBytes,
           [(512, 0wx05)] @ u16Edits (515, 1) @ u16Edits (517, 400) @ u32Edits (520, 2)
           @ u16Edits (524, 400) @ u32Edits (512 + 400, 999999) @ [(512 + 404, 0wx01)])),
         ("freeblock-self-cycle", mutateBytes (rbBytes,
           u16Edits (513, 250) @ u16Edits (512 + 250, 250) @ u16Edits (512 + 252, 8))),
         ("freelist-self-cycle", mutateBytes (rbBytes,
           u32Edits (32, 2) @ u32Edits (36, 1) @ u32Edits (512, 2) @ u32Edits (516, 0))),
         ("freelist-huge-leaves", mutateBytes (rbBytes,
           u32Edits (32, 2) @ u32Edits (36, 500) @ u32Edits (512, 0) @ u32Edits (516, 999999))),
         ("overflow-self-cycle", mutateBytes (rbBytes, u32Edits (Word8Vector.length rbBytes - 512, 3))),
         ("truncated-db", Word8VectorSlice.vector (Word8VectorSlice.slice (rbBytes, 0, SOME 150)))]

      val () =
        List.app (fn (tag, mutated) =>
          let
            val v = loadFilesIntoSim ([(pRb, mutated)], 0w9001)
          in
            check ("corrupt structured case safe: " ^ tag, exerciseCorruptVfs (v, pRb))
          end) structuredCases

      (* 2. Seeded PRNG bit-flipping fuzzer across 200 DB & WAL images *)
      val genRef = ref (Random.fromSeed 0w9999)
      fun fuzzLoop (i : int) : unit =
        if i >= 200 then ()
        else
          let
            fun nextInt b =
              let val (w, g') = Random.below (Word64.fromInt b) (!genRef)
              in genRef := g'; Word64.toInt w
              end
            val nMut = 1 + nextInt 6
            val rbLen = Word8Vector.length rbBytes
            val edits =
              List.tabulate (nMut, fn _ =>
                let
                  val off = nextInt rbLen
                  val cur = Word8.toInt (Word8Vector.sub (rbBytes, off))
                  val mask = 1 + nextInt 255
                in
                  (off, Word8.fromInt (Word8.toInt (Word8.xorb (Word8.fromInt cur, Word8.fromInt mask))))
                end)
            val mutatedRb = mutateBytes (rbBytes, edits)
            val v1 = loadFilesIntoSim ([(pRb, mutatedRb)], Word64.fromInt (9100 + i))
            val ok1 = exerciseCorruptVfs (v1, pRb)
            val () = check ("fuzz DB bitflip #" ^ Int.toString i, ok1)

            (* Also fuzz WAL file bytes every 2nd iteration *)
            val ok2 =
              if i mod 2 = 0 then
                let
                  val walMutatedFiles =
                    List.map (fn (p, bytes) =>
                      if String.isSuffix "-wal" p andalso Word8Vector.length bytes > 0 then
                        let
                          val wLen = Word8Vector.length bytes
                          val wEdits = List.tabulate (3, fn _ => (nextInt wLen, Word8.fromInt (nextInt 256)))
                        in
                          (p, mutateBytes (bytes, wEdits))
                        end
                      else (p, bytes)) walBaseSnap
                  val v2 = loadFilesIntoSim (walMutatedFiles, Word64.fromInt (9500 + i))
                in
                  exerciseCorruptVfs (v2, pWal)
                end
              else true
            val () = check ("fuzz WAL bitflip #" ^ Int.toString i, ok2)
          in
            fuzzLoop (i + 1)
          end
    in
      fuzzLoop 0
    end

  val tests =
    Test.describe "sqlite-sim-faults"
      [Test.it "exhaustive-power-cut-sweeps" testExhaustivePowerCutSweeps,
       Test.it "io-error-and-space-exhaustion" testIoErrorAndSpaceExhaustion,
       Test.it "multi-connection-strict-serializability" testMultiConnectionStrictSerializability,
       Test.it "corrupt-database-fuzzer" testCorruptDatabaseFuzzer]
end

structure SqliteSimFaultsMain = Main (struct val name = "sqlite-sim-faults" val tests = SqliteSimFaultsTest.tests end)
val () = SqliteSimFaultsMain.main ()
