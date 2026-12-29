(* libraries: test/unit sqlite *)
(* Unit tests for lib/sqlite M5: Write-Ahead Log (WAL), -shm WAL-index,
   snapshot isolation, checkpoints, savepoints, crash recovery, journal_mode
   1 <-> 2 switching, and live simultaneous cross-process Python sqlite3 interop. *)
structure SqliteWalTest =
struct
  val check = Expect.that

  fun mkPage (ps : int, tag : int, seed : int) : Word8Vector.vector =
    Word8Vector.tabulate (ps, fn i =>
      if i = 0 then Word8.fromInt (tag mod 256)
      else Word8.fromInt ((i * 37 + tag * 19 + seed) mod 251))

  fun makeHeaderPage (ps : int, writeVer : int, readVer : int, appId : Int32.int, dbPages : Word32.word)
        : Word8Vector.vector =
    let
      val hdr0 = SqliteFormat.defaultHeader {pageSize = ps, encoding = SqliteValue.Utf8}
      val hdr : SqliteFormat.db_header =
        {pageSize = #pageSize hdr0,
         writeVersion = writeVer,
         readVersion = readVer,
         reservedSpace = #reservedSpace hdr0,
         maxEmbeddedPayloadFrac = #maxEmbeddedPayloadFrac hdr0,
         minEmbeddedPayloadFrac = #minEmbeddedPayloadFrac hdr0,
         leafPayloadFrac = #leafPayloadFrac hdr0,
         fileChangeCounter = #fileChangeCounter hdr0,
         databaseSizePages = dbPages,
         firstFreelistTrunk = #firstFreelistTrunk hdr0,
         totalFreelistPages = #totalFreelistPages hdr0,
         schemaCookie = #schemaCookie hdr0,
         schemaFormat = #schemaFormat hdr0,
         defaultCacheSize = #defaultCacheSize hdr0,
         largestRootPage = #largestRootPage hdr0,
         textEncoding = #textEncoding hdr0,
         userVersion = #userVersion hdr0,
         incrementalVacuum = #incrementalVacuum hdr0,
         applicationId = appId,
         versionValidFor = #fileChangeCounter hdr0,
         sqliteVersionNumber = #sqliteVersionNumber hdr0}
      val hb = SqliteFormat.encodeDbHeader hdr
    in
      Word8Vector.tabulate (ps, fn i =>
        if i < 100 then Word8Vector.sub (hb, i)
        else Word8.fromInt ((i + 13) mod 251))
    end

  fun walCfg (v : SqliteVfs.vfs, path : string, ps : int, autoCkpt : int, busyMs : int)
        : SqlitePager.pager_config =
    {vfs = v,
     path = path,
     readOnly = false,
     create = true,
     pageSize = ps,
     cachePages = 16,
     journalMode = SqlitePager.JournalWal,
     synchronous = SqlitePager.SyncFull,
     lockingMode = SqlitePager.LockingNormal,
     walAutoCheckpoint = autoCkpt,
     busyTimeoutMs = busyMs}

  fun expectPagerErr (label : string, pred : SqliteVfs.io_error_kind -> bool, f : unit -> 'a) : unit =
    let
      val ok =
        (ignore (f ()); false)
        handle SqlitePager.PagerError (k, _) => pred k
    in
      check (label, ok)
    end

  fun cleanupDisk (v : SqliteVfs.vfs, dbPath : string) : unit =
    (if SqliteVfs.fileExists (v, dbPath) then SqliteVfs.deleteFile (v, dbPath, false) else ();
     if SqliteVfs.fileExists (v, dbPath ^ "-wal") then SqliteVfs.deleteFile (v, dbPath ^ "-wal", false) else ();
     if SqliteVfs.fileExists (v, dbPath ^ "-shm") then SqliteVfs.deleteFile (v, dbPath ^ "-shm", false) else ();
     if SqliteVfs.fileExists (v, dbPath ^ "-journal") then SqliteVfs.deleteFile (v, dbPath ^ "-journal", false) else ();
     if SqliteVfs.fileExists (v, dbPath ^ "-subjournal") then SqliteVfs.deleteFile (v, dbPath ^ "-subjournal", false) else ())
    handle SqliteVfs.VfsError _ => ()

  fun testBasicCommitRollbackAndMultiRegion () =
    let
      val dv = SqliteVfs.diskVfs ()
      val base = OS.FileSys.tmpName ()
      val () = OS.FileSys.remove base handle OS.SysErr _ => ()
      val dbPath = base ^ "_wal_basic.db"
      val () = cleanupDisk (dv, dbPath)

      val p1 = SqlitePager.openPager (walCfg (dv, dbPath, 512, 0, 0))
      val () = check ("wal files created on disk",
        SqliteVfs.fileExists (dv, dbPath ^ "-wal") andalso SqliteVfs.fileExists (dv, dbPath ^ "-shm"))

      (* Tx1: 3 pages *)
      val () = SqlitePager.beginWrite p1
      val _ = SqlitePager.allocatePage p1
      val _ = SqlitePager.allocatePage p1
      val _ = SqlitePager.allocatePage p1
      val d1 = makeHeaderPage (512, 2, 2, 4242, 0w3)
      val d2 = mkPage (512, 2, 10)
      val d3 = mkPage (512, 3, 20)
      val () = SqlitePager.writePage (p1, 0w1, d1)
      val () = SqlitePager.writePage (p1, 0w2, d2)
      val () = SqlitePager.writePage (p1, 0w3, d3)
      val () = SqlitePager.commit p1
      val () = check ("tx1 pageCount = 3", SqlitePager.pageCount p1 = 0w3)

      (* Tx2: modify + allocate + rollback *)
      val () = SqlitePager.beginWrite p1
      val _ = SqlitePager.allocatePage p1
      val () = SqlitePager.writePage (p1, 0w2, mkPage (512, 2, 99))
      val () = SqlitePager.writePage (p1, 0w4, mkPage (512, 4, 99))
      val () = SqlitePager.rollback p1
      val () = check ("rollback restores pageCount = 3", SqlitePager.pageCount p1 = 0w3)
      val () = SqlitePager.beginRead p1
      val () = check ("rollback kept page 2 = d2", SqlitePager.getPage (p1, 0w2) = d2)
      val () = check ("rollback kept page 3 = d3", SqlitePager.getPage (p1, 0w3) = d3)
      val () = SqlitePager.endRead p1

      (* Multi-region test: write > 4062 frames across commits to exercise Region 1 in -shm *)
      fun writeBatch (pgStart : int, count : int, seed : int) =
        let
          val () = SqlitePager.beginWrite p1
          fun loop i =
            if i >= count then ()
            else
              let
                val pg = Word32.fromInt (pgStart + i)
              in
                SqlitePager.writePage (p1, pg, mkPage (512, pgStart + i, seed));
                loop (i + 1)
              end
          val () = loop 0
        in
          SqlitePager.commit p1
        end
      val () = writeBatch (2, 2100, 11)
      val () = writeBatch (2, 2100, 22)
      val () = SqlitePager.beginRead p1
      val () = check ("multi-region shm > 4062 frames page 200 matches seed 22",
        SqlitePager.getPage (p1, 0w200) = mkPage (512, 200, 22))
      val () = check ("multi-region shm > 4062 frames page 2101 matches seed 22",
        SqlitePager.getPage (p1, 0w2101) = mkPage (512, 2101, 22))
      val () = SqlitePager.endRead p1

      (* Close last connection: checkpoints and deletes -wal and -shm *)
      val () = SqlitePager.closePager p1
      val () = check ("last WAL close removes -wal", not (SqliteVfs.fileExists (dv, dbPath ^ "-wal")))
      val () = check ("last WAL close removes -shm", not (SqliteVfs.fileExists (dv, dbPath ^ "-shm")))

      (* Reopen and verify all data is durable in .db *)
      val p2 = SqlitePager.openPager (walCfg (dv, dbPath, 512, 0, 0))
      val () = SqlitePager.beginRead p2
      val () = check ("reopen detects JournalWal from header",
        SqlitePager.journalMode p2 = SqlitePager.JournalWal)
      val () = check ("reopen page 200 durable in .db",
        SqlitePager.getPage (p2, 0w200) = mkPage (512, 200, 22))
      val () = check ("reopen page 2101 durable in .db",
        SqlitePager.getPage (p2, 0w2101) = mkPage (512, 2101, 22))
      val () = check ("reopen appId = 4242",
        #applicationId (SqlitePager.dbHeader p2) = 4242)
      val () = SqlitePager.endRead p2
      val () = SqlitePager.closePager p2
      val () = cleanupDisk (dv, dbPath)
    in
      ()
    end

  fun testSavepointsInWal () =
    let
      val (_, v) = SqliteVfs.simVfs (SqliteVfs.defaultSimConfig 0w515)
      val p = SqlitePager.openPager (walCfg (v, "/sim/wal_sp.db", 512, 0, 0))
      val p1a = makeHeaderPage (512, 2, 2, 100, 0w3)
      val p2a = mkPage (512, 2, 1)
      val p3a = mkPage (512, 3, 1)
      val () = SqlitePager.beginWrite p
      val _ = SqlitePager.allocatePage p
      val _ = SqlitePager.allocatePage p
      val _ = SqlitePager.allocatePage p
      val () = SqlitePager.writePage (p, 0w1, p1a)
      val () = SqlitePager.writePage (p, 0w2, p2a)
      val () = SqlitePager.writePage (p, 0w3, p3a)
      val () = SqlitePager.commit p

      val () = SqlitePager.beginWrite p
      val sp1 = SqlitePager.savepoint p
      val p2b = mkPage (512, 2, 2)
      val pg4 = SqlitePager.allocatePage p
      val () = SqlitePager.writePage (p, 0w2, p2b)
      val () = SqlitePager.writePage (p, pg4, mkPage (512, 4, 2))

      val sp2 = SqlitePager.savepoint p
      val () = SqlitePager.writePage (p, 0w2, mkPage (512, 2, 3))
      val pg5 = SqlitePager.allocatePage p
      val () = SqlitePager.writePage (p, pg5, mkPage (512, 5, 3))

      val () = SqlitePager.rollbackToSavepoint (p, sp2)
      val () = check ("wal savepoint rollbackTo sp2 pageCount = 4", SqlitePager.pageCount p = 0w4)
      val () = check ("wal savepoint rollbackTo sp2 page 2 = p2b", SqlitePager.getPage (p, 0w2) = p2b)
      val () = SqlitePager.releaseSavepoint (p, sp2)
      val () = SqlitePager.rollbackToSavepoint (p, sp1)
      val () = check ("wal savepoint rollbackTo sp1 pageCount = 3", SqlitePager.pageCount p = 0w3)
      val () = check ("wal savepoint rollbackTo sp1 page 2 = p2a", SqlitePager.getPage (p, 0w2) = p2a)

      (* Subjournal spill in WAL mode *)
      fun spillPages i =
        if i >= 60 then ()
        else
          let val pg = SqlitePager.allocatePage p
          in SqlitePager.writePage (p, pg, mkPage (512, i, 7)); spillPages (i + 1)
          end
      val () = spillPages 0
      val () = SqlitePager.rollbackToSavepoint (p, sp1)
      val () = check ("wal subjournal rollback restores pageCount = 3", SqlitePager.pageCount p = 0w3)
      val p3b = mkPage (512, 3, 9)
      val () = SqlitePager.writePage (p, 0w3, p3b)
      val () = SqlitePager.releaseSavepoint (p, sp1)
      val () = SqlitePager.commit p

      val () = SqlitePager.beginRead p
      val () = check ("wal post-savepoint page 2 = p2a", SqlitePager.getPage (p, 0w2) = p2a)
      val () = check ("wal post-savepoint page 3 = p3b", SqlitePager.getPage (p, 0w3) = p3b)
      val () = SqlitePager.endRead p
      val () = SqlitePager.closePager p
    in
      ()
    end

  fun testSnapshotIsolationAndCheckpoints () =
    let
      val (_, v) = SqliteVfs.simVfs (SqliteVfs.defaultSimConfig 0w616)
      val path = "/sim/wal_snap.db"
      val pw = SqlitePager.openPager (walCfg (v, path, 512, 0, 0))
      val pr1 = SqlitePager.openPager (walCfg (v, path, 512, 0, 0))
      val pr2 = SqlitePager.openPager (walCfg (v, path, 512, 0, 0))

      (* Tx1: pages 1..3 *)
      val () = SqlitePager.beginWrite pw
      val _ = SqlitePager.allocatePage pw
      val _ = SqlitePager.allocatePage pw
      val _ = SqlitePager.allocatePage pw
      val () = SqlitePager.writePage (pw, 0w1, makeHeaderPage (512, 2, 2, 1, 0w3))
      val p2v1 = mkPage (512, 2, 1)
      val () = SqlitePager.writePage (pw, 0w2, p2v1)
      val () = SqlitePager.writePage (pw, 0w3, mkPage (512, 3, 1))
      val () = SqlitePager.commit pw

      (* pr1 acquires snapshot at Tx1 *)
      val () = SqlitePager.beginRead pr1
      val () = check ("pr1 sees Tx1 page 2", SqlitePager.getPage (pr1, 0w2) = p2v1)

      (* pw commits Tx2 and Tx3 while pr1 stays open *)
      val () = SqlitePager.beginWrite pw
      val p2v2 = mkPage (512, 2, 2)
      val () = SqlitePager.writePage (pw, 0w2, p2v2)
      val () = SqlitePager.commit pw

      val () = SqlitePager.beginWrite pw
      val p2v3 = mkPage (512, 2, 3)
      val () = SqlitePager.writePage (pw, 0w2, p2v3)
      val () = SqlitePager.commit pw

      (* pr2 acquires snapshot at Tx3 *)
      val () = SqlitePager.beginRead pr2
      val () = check ("pr2 sees Tx3 page 2", SqlitePager.getPage (pr2, 0w2) = p2v3)
      (* pr1 MUST still see Tx1 *)
      val () = check ("pr1 still isolated at Tx1 page 2", SqlitePager.getPage (pr1, 0w2) = p2v1)

      (* PASSIVE checkpoint caps at pr1's read mark (frame 3); FULL/RESTART/TRUNCATE report busy *)
      val resP = SqlitePager.checkpoint (pw, SqlitePager.CheckpointPassive)
      val () = check ("PASSIVE checkpoint not busy", not (#busy resP))
      val () = check ("PASSIVE checkpoint capped at pr1 read mark",
        #checkpointedFrames resP < #logFrames resP andalso #checkpointedFrames resP >= 3)
      val resFBusy = SqlitePager.checkpoint (pw, SqlitePager.CheckpointFull)
      val () = check ("FULL checkpoint busy while pr1 open", #busy resFBusy)
      val resRBusy = SqlitePager.checkpoint (pw, SqlitePager.CheckpointRestart)
      val () = check ("RESTART checkpoint busy while pr1 open", #busy resRBusy)
      val resTBusy = SqlitePager.checkpoint (pw, SqlitePager.CheckpointTruncate)
      val () = check ("TRUNCATE checkpoint busy while pr1 open", #busy resTBusy)
      val () = check ("pr1 STILL sees Tx1 after partial passive ckpt",
        SqlitePager.getPage (pr1, 0w2) = p2v1)

      (* Release pr1 and pr2; now FULL/RESTART/TRUNCATE succeed *)
      val () = SqlitePager.endRead pr1
      val () = SqlitePager.endRead pr2
      val resFull = SqlitePager.checkpoint (pw, SqlitePager.CheckpointFull)
      val () = check ("FULL checkpoint succeeds once readers end",
        not (#busy resFull) andalso #checkpointedFrames resFull = #logFrames resFull)

      (* Commit Tx4: WAL wraps around because all frames were backfilled and no readers hold 1..4 *)
      val () = SqlitePager.beginWrite pw
      val p2v4 = mkPage (512, 2, 4)
      val () = SqlitePager.writePage (pw, 0w2, p2v4)
      val () = SqlitePager.commit pw
      val resRestart = SqlitePager.checkpoint (pw, SqlitePager.CheckpointRestart)
      val () = check ("RESTART checkpoint succeeds and wrapped to <= 2 frames",
        not (#busy resRestart) andalso #logFrames resRestart <= 2 andalso #checkpointedFrames resRestart = #logFrames resRestart)

      val resTrunc = SqlitePager.checkpoint (pw, SqlitePager.CheckpointTruncate)
      val () = check ("TRUNCATE checkpoint zeroes WAL",
        not (#busy resTrunc) andalso #logFrames resTrunc = 0 andalso #checkpointedFrames resTrunc = 0)
      val wfCheck = SqliteVfs.openFile (v, path ^ "-wal", [SqliteVfs.ReadOnly, SqliteVfs.Wal])
      val wfSz = SqliteVfs.fileSize wfCheck
      val () = SqliteVfs.closeFile wfCheck
      val () = check ("-wal truncated to 0 bytes", wfSz = Position.fromInt 0)

      (* Concurrent write contention IoBusy *)
      val () = SqlitePager.beginWrite pw
      val () = expectPagerErr ("concurrent WAL writer blocked -> IoBusy",
        fn SqliteVfs.IoBusy => true | _ => false,
        fn () => SqlitePager.beginWrite pr1)
      val () = SqlitePager.rollback pw

      (* Auto-checkpoint threshold *)
      val () = SqlitePager.closePager pr1
      val () = SqlitePager.closePager pr2
      val () = SqlitePager.closePager pw
      val pa = SqlitePager.openPager (walCfg (v, path, 512, 4, 0))
      val () = SqlitePager.beginWrite pa
      val () = SqlitePager.writePage (pa, 0w2, mkPage (512, 2, 50))
      val () = SqlitePager.writePage (pa, 0w3, mkPage (512, 3, 50))
      val () = SqlitePager.commit pa
      val () = SqlitePager.beginWrite pa
      val () = SqlitePager.writePage (pa, 0w2, mkPage (512, 2, 51))
      val () = SqlitePager.writePage (pa, 0w3, mkPage (512, 3, 51))
      val () = SqlitePager.commit pa
      val resAuto = SqlitePager.checkpoint (pa, SqlitePager.CheckpointPassive)
      val () = check ("walAutoCheckpoint=4 triggered passive backfill",
        #checkpointedFrames resAuto = #logFrames resAuto andalso #logFrames resAuto > 0)
      val () = SqlitePager.closePager pa
    in
      ()
    end

  fun testJournalModeSwitching () =
    let
      val dv = SqliteVfs.diskVfs ()
      val base = OS.FileSys.tmpName ()
      val () = OS.FileSys.remove base handle OS.SysErr _ => ()
      val dbPath = base ^ "_switch.db"
      val () = cleanupDisk (dv, dbPath)

      val p1 = SqlitePager.openPager
        {vfs = dv, path = dbPath, readOnly = false, create = true,
         pageSize = 512, cachePages = 8, journalMode = SqlitePager.JournalDelete,
         synchronous = SqlitePager.SyncFull, lockingMode = SqlitePager.LockingNormal,
         walAutoCheckpoint = 1000, busyTimeoutMs = 0}
      val () = SqlitePager.beginWrite p1
      val _ = SqlitePager.allocatePage p1
      val _ = SqlitePager.allocatePage p1
      val () = SqlitePager.writePage (p1, 0w1, makeHeaderPage (512, 1, 1, 555, 0w2))
      val d2a = mkPage (512, 2, 1)
      val () = SqlitePager.writePage (p1, 0w2, d2a)
      val () = SqlitePager.commit p1
      val () = check ("initial writeVersion = 1", #writeVersion (SqlitePager.dbHeader p1) = 1)

      (* Switch 1 -> 2 (DELETE -> WAL) *)
      val m1 = SqlitePager.setJournalMode (p1, SqlitePager.JournalWal)
      val () = check ("switched to JournalWal", m1 = SqlitePager.JournalWal)
      val () = SqlitePager.beginRead p1
      val hWal = SqlitePager.dbHeader p1
      val () = check ("header writeVersion=2, readVersion=2",
        #writeVersion hWal = 2 andalso #readVersion hWal = 2)
      val () = SqlitePager.endRead p1

      (* Commit in WAL mode *)
      val () = SqlitePager.beginWrite p1
      val d2b = mkPage (512, 2, 2)
      val () = SqlitePager.writePage (p1, 0w2, d2b)
      val () = SqlitePager.commit p1

      (* Cannot leave WAL mode while p2 is open *)
      val p2 = SqlitePager.openPager (walCfg (dv, dbPath, 512, 0, 0))
      val () = expectPagerErr ("leaving WAL blocked by second connection",
        fn SqliteVfs.IoBusy => true | _ => false,
        fn () => SqlitePager.setJournalMode (p1, SqlitePager.JournalDelete))
      val () = SqlitePager.closePager p2

      (* Switch 2 -> 1 (WAL -> DELETE) *)
      val m2 = SqlitePager.setJournalMode (p1, SqlitePager.JournalDelete)
      val () = check ("switched back to JournalDelete", m2 = SqlitePager.JournalDelete)
      val () = check ("-wal deleted on leaving WAL", not (SqliteVfs.fileExists (dv, dbPath ^ "-wal")))
      val () = check ("-shm deleted on leaving WAL", not (SqliteVfs.fileExists (dv, dbPath ^ "-shm")))
      val () = SqlitePager.beginRead p1
      val hDel = SqlitePager.dbHeader p1
      val () = check ("header writeVersion=1, readVersion=1",
        #writeVersion hDel = 1 andalso #readVersion hDel = 1)
      val () = check ("page 2 preserved across WAL -> DELETE", SqlitePager.getPage (p1, 0w2) = d2b)
      val () = SqlitePager.endRead p1
      val () = SqlitePager.closePager p1
      val () = cleanupDisk (dv, dbPath)
    in
      ()
    end

  fun testSimWalCrashRecovery () =
    let
      val (env, v) = SqliteVfs.simVfs (SqliteVfs.defaultSimConfig 0w717)
      val path = "/sim/wal_crash.db"
      val p1 = SqlitePager.openPager (walCfg (v, path, 512, 0, 0))
      val () = SqlitePager.beginWrite p1
      val _ = SqlitePager.allocatePage p1
      val _ = SqlitePager.allocatePage p1
      val () = SqlitePager.writePage (p1, 0w1, makeHeaderPage (512, 2, 2, 909, 0w2))
      val p2Tx1 = mkPage (512, 2, 10)
      val () = SqlitePager.writePage (p1, 0w2, p2Tx1)
      val () = SqlitePager.commit p1

      (* Inject IoFsync during Tx2 commit (after WAL frames written, before sync finishes) *)
      val st0 = SqliteVfs.simStats env
      val () = SqliteVfs.simSetConfig (env,
        {seed = 0w717, sectorSize = 512, failAfterWrites = NONE,
         failAfterSyncs = SOME (#syncs st0), ioErrorRatePpm = 0,
         shortReadRatePpm = 0, enospcLimitBytes = NONE,
         tearSectorOnCrash = true, reorderUnflushed = true})
      val () = SqlitePager.beginWrite p1
      val () = SqlitePager.writePage (p1, 0w2, mkPage (512, 2, 99))
      val _ = SqlitePager.allocatePage p1
      val hitSyncErr =
        (SqlitePager.commit p1; false)
        handle SqlitePager.PagerError (SqliteVfs.IoFsync, _) => true
      val () = check ("tx2 WAL commit hit injected IoFsync", hitSyncErr)

      (* Sudden power cut wipes -shm and tears unflushed WAL tail *)
      val () = SqliteVfs.simPowerCut env
      val () = SqliteVfs.simSetConfig (env, SqliteVfs.defaultSimConfig 0w717)

      val p2 = SqlitePager.openPager (walCfg (v, path, 512, 0, 0))
      val () = SqlitePager.beginRead p2
      val () = check ("recovered WAL pageCount = 2", SqlitePager.pageCount p2 = 0w2)
      val () = check ("recovered WAL appId = 909", #applicationId (SqlitePager.dbHeader p2) = 909)
      val () = check ("recovered WAL page 2 matches Tx1", SqlitePager.getPage (p2, 0w2) = p2Tx1)
      val () = SqlitePager.endRead p2

      (* Now commit Tx3 and power-cut DURING checkpoint before DB sync *)
      val () = SqlitePager.beginWrite p2
      val p2Tx3 = mkPage (512, 2, 33)
      val () = SqlitePager.writePage (p2, 0w2, p2Tx3)
      val () = SqlitePager.commit p2
      val st1 = SqliteVfs.simStats env
      val () = SqliteVfs.simSetConfig (env,
        {seed = 0w717, sectorSize = 512, failAfterWrites = NONE,
         failAfterSyncs = SOME (#syncs st1 + 1), ioErrorRatePpm = 0,
         shortReadRatePpm = 0, enospcLimitBytes = NONE,
         tearSectorOnCrash = true, reorderUnflushed = true})
      val ckptFailed =
        (ignore (SqlitePager.checkpoint (p2, SqlitePager.CheckpointFull)); false)
        handle SqlitePager.PagerError (SqliteVfs.IoFsync, _) => true
      val () = check ("checkpoint hit injected IoFsync on DB sync", ckptFailed)
      val () = SqliteVfs.simPowerCut env
      val () = SqliteVfs.simSetConfig (env, SqliteVfs.defaultSimConfig 0w717)

      val p3 = SqlitePager.openPager (walCfg (v, path, 512, 0, 0))
      val () = SqlitePager.beginRead p3
      val () = check ("post-ckpt-crash recovery sees Tx3 page 2",
        SqlitePager.getPage (p3, 0w2) = p2Tx3)
      val () = SqlitePager.endRead p3
      val resCk = SqlitePager.checkpoint (p3, SqlitePager.CheckpointTruncate)
      val () = check ("re-checkpoint after crash succeeds", not (#busy resCk))
      val () = SqlitePager.closePager p3
    in
      ()
    end

  fun getU16BE (v : Word8Vector.vector, off : int) : int =
    Word8.toInt (Word8Vector.sub (v, off)) * 256 + Word8.toInt (Word8Vector.sub (v, off + 1))

  fun getI64BE (v : Word8Vector.vector, off : int) : Int64.int =
    let
      fun loop (i : int, acc : Word64.word) : Int64.int =
        if i >= 8 then Int64.fromLarge (Word64.toLargeIntX acc)
        else
          let val b = Word64.fromInt (Word8.toInt (Word8Vector.sub (v, off + i)))
          in loop (i + 1, Word64.orb (Word64.<< (acc, 0w8), b))
          end
    in
      loop (0, 0w0)
    end

  fun encodeI64BE (x : Int64.int) : Word8Vector.vector =
    let
      val w = Word64.fromLargeInt (Int64.toLarge x)
    in
      Word8Vector.tabulate (8, fn i =>
        Word8.fromInt (Word64.toInt (Word64.andb (Word64.>> (w, Word.fromInt ((7 - i) * 8)), 0wxFF))))
    end

  (* Read/update the 8-byte BE Int64 blob in rowid=1 of LeafTable page 2 *)
  fun readLedgerBal (pg2 : Word8Vector.vector) : Int64.int =
    let
      val bh = SqliteFormat.decodePageHeader (pg2, 0)
      val n = #cellCount bh
      fun findCell i =
        if i >= n then raise Fail "rowid 1 not found on page 2"
        else
          let
            val cellOff = getU16BE (pg2, 8 + 2 * i)
            val (plenW, p1) = SqliteFormat.decodeVarint (pg2, cellOff)
            val (ridW, p2) = SqliteFormat.decodeVarint (pg2, p1)
          in
            if ridW = (0w1 : Word64.word) then
              let
                val plen = Word64.toInt plenW
                val recBytes = Word8VectorSlice.vector (Word8VectorSlice.slice (pg2, p2, SOME plen))
                val vals = SqliteFormat.decodeRecord (SqliteValue.Utf8, recBytes)
              in
                case vals of
                  [_, SqliteValue.Blob b] => getI64BE (b, 0)
                | _ => raise Fail "unexpected ledger record shape"
              end
            else findCell (i + 1)
          end
    in
      findCell 0
    end

  fun updateLedgerBal (pg2 : Word8Vector.vector, newBal : Int64.int) : Word8Vector.vector =
    let
      val bh = SqliteFormat.decodePageHeader (pg2, 0)
      val n = #cellCount bh
      fun findCellOff i =
        if i >= n then raise Fail "rowid 1 not found on page 2"
        else
          let
            val cellOff = getU16BE (pg2, 8 + 2 * i)
            val (plenW, p1) = SqliteFormat.decodeVarint (pg2, cellOff)
            val (ridW, p2) = SqliteFormat.decodeVarint (pg2, p1)
          in
            if ridW = (0w1 : Word64.word) then (p2, Word64.toInt plenW)
            else findCellOff (i + 1)
          end
      val (recOff, plen) = findCellOff 0
      val newRec = SqliteFormat.encodeRecord (SqliteValue.Utf8, [SqliteValue.Null, SqliteValue.Blob (encodeI64BE newBal)])
      val () = if Word8Vector.length newRec <> plen then raise Fail "record size mismatch" else ()
      val pgArr = Word8Array.array (Word8Vector.length pg2, 0w0)
      val () = Word8Array.copyVec {src = pg2, dst = pgArr, di = 0}
      val () = Word8Array.copyVec {src = newRec, dst = pgArr, di = recOff}
    in
      Word8Array.vector pgArr
    end

  fun writeLine (fd : Posix.IO.file_desc, s : string) : unit =
    let
      val bytes = Byte.stringToBytes (s ^ "\n")
      val len = Word8Vector.length bytes
      fun loop pos =
        if pos >= len then ()
        else
          let val n = Posix.IO.writeVec (fd, Word8VectorSlice.slice (bytes, pos, NONE))
          in loop (pos + n)
          end
    in
      loop 0
    end

  fun readLine (fd : Posix.IO.file_desc) : string =
    let
      fun loop acc =
        let
          val v = Posix.IO.readVec (fd, 1)
        in
          if Word8Vector.length v = 0 then String.implode (List.rev acc)
          else
            let val ch = Byte.byteToChar (Word8Vector.sub (v, 0))
            in if ch = #"\n" then String.implode (List.rev acc)
               else loop (ch :: acc)
            end
        end
    in
      loop []
    end

  fun testLiveCrossProcessPythonSqlite () =
    let
      val dv = SqliteVfs.diskVfs ()
      val base = OS.FileSys.tmpName ()
      val () = OS.FileSys.remove base handle OS.SysErr _ => ()
      val dbPath = base ^ "_xproc.db"
      val () = cleanupDisk (dv, dbPath)

      val {infd = p2cIn, outfd = p2cOut} = Posix.IO.pipe ()
      val {infd = c2pIn, outfd = c2pOut} = Posix.IO.pipe ()
      val inFdStr = Int.toString (SysWord.toInt (Posix.FileSys.fdToWord p2cIn))
      val outFdStr = Int.toString (SysWord.toInt (Posix.FileSys.fdToWord c2pOut))

      val pyScript = String.concatWith "\n"
        ["import os, sys, struct, sqlite3",
         "db_path, in_fd, out_fd = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])",
         "r_f = os.fdopen(in_fd, 'r')",
         "w_f = os.fdopen(out_fd, 'w', buffering=1)",
         "def send(msg): w_f.write(msg + '\\n'); w_f.flush()",
         "def recv(): return r_f.readline().strip()",
         "conn = sqlite3.connect(db_path, timeout=10.0, isolation_level=None)",
         "conn.execute('PRAGMA page_size = 4096')",
         "conn.execute('PRAGMA journal_mode = WAL')",
         "conn.execute('PRAGMA synchronous = FULL')",
         "conn.execute('PRAGMA wal_autocheckpoint = 0')",
         "conn.execute('BEGIN IMMEDIATE')",
         "conn.execute('CREATE TABLE ledger (id INTEGER PRIMARY KEY, bal BLOB)')",
         "conn.execute('INSERT INTO ledger VALUES (1, ?)', (struct.pack(\">q\", 10),))",
         "conn.execute('PRAGMA user_version = 1')",
         "conn.execute('COMMIT')",
         "send('READY1')",
         "assert recv() == 'HOLDING'",
         "conn.execute('BEGIN IMMEDIATE')",
         "conn.execute('UPDATE ledger SET bal = ? WHERE id = 1', (struct.pack(\">q\", 20),))",
         "conn.execute('PRAGMA user_version = 2')",
         "conn.execute('COMMIT')",
         "conn.execute('PRAGMA wal_checkpoint(PASSIVE)')",
         "send('COMMITTED2')",
         "assert recv() == 'PHASE_B'",
         "for _ in range(20):",
         "    conn.execute('BEGIN IMMEDIATE')",
         "    row = conn.execute('SELECT bal FROM ledger WHERE id = 1').fetchone()",
         "    cur = struct.unpack('>q', row[0])[0]",
         "    conn.execute('UPDATE ledger SET bal = ? WHERE id = 1', (struct.pack('>q', cur + 1),))",
         "    conn.execute('COMMIT')",
         "send('PY_DONE')",
         "assert recv() == 'CHECK'",
         "ic = conn.execute('PRAGMA integrity_check').fetchall()",
         "bal = struct.unpack('>q', conn.execute('SELECT bal FROM ledger WHERE id = 1').fetchone()[0])[0]",
         "uv = conn.execute('PRAGMA user_version').fetchone()[0]",
         "conn.execute('PRAGMA wal_checkpoint(PASSIVE)')",
         "conn.close()",
         "send(f'OK:{ic[0][0]}:{bal}:{uv}')"]

      val pid =
        case Posix.Process.fork () of
          NONE =>
            (Posix.IO.close p2cOut;
             Posix.IO.close c2pIn;
             Posix.Process.execp ("python3", ["python3", "-c", pyScript, dbPath, inFdStr, outFdStr])
             handle _ => Posix.Process.exit 0w127)
        | SOME p => p

      val () = (Posix.IO.close p2cIn; Posix.IO.close c2pOut)

      val msg1 = readLine c2pIn
      val () = check ("python child initialized WAL db", msg1 = "READY1")

      val rp = SqlitePager.openPager (walCfg (dv, dbPath, 4096, 0, 10000))
      val () = SqlitePager.beginRead rp
      val () = check ("rune reads user_version=1 from live Python WAL",
        #userVersion (SqlitePager.dbHeader rp) = 1)
      val () = check ("rune reads bal=10 from live Python WAL",
        readLedgerBal (SqlitePager.getPage (rp, 0w2)) = (10 : Int64.int))
      val () = writeLine (p2cOut, "HOLDING")

      val msg2 = readLine c2pIn
      val () = check ("python committed tx2 and ran passive ckpt", msg2 = "COMMITTED2")
      val () = check ("rune snapshot still isolated at user_version=1",
        #userVersion (SqlitePager.dbHeader rp) = 1)
      val () = check ("rune snapshot still isolated at bal=10",
        readLedgerBal (SqlitePager.getPage (rp, 0w2)) = (10 : Int64.int))
      val () = SqlitePager.endRead rp

      val () = SqlitePager.beginRead rp
      val () = check ("rune new snapshot sees user_version=2",
        #userVersion (SqlitePager.dbHeader rp) = 2)
      val () = check ("rune new snapshot sees bal=20",
        readLedgerBal (SqlitePager.getPage (rp, 0w2)) = (20 : Int64.int))
      val () = SqlitePager.endRead rp

      (* Phase B: simultaneous contending writes between Python and Rune *)
      val () = writeLine (p2cOut, "PHASE_B")
      fun runeLoop i =
        if i >= 20 then ()
        else
          let
            val () = SqlitePager.beginWrite rp
            val pg1 = SqlitePager.getPage (rp, 0w1)
            val hdr = SqliteFormat.decodeDbHeader pg1
            val pg2 = SqlitePager.getPage (rp, 0w2)
            val curBal = readLedgerBal pg2
            val newPg2 = updateLedgerBal (pg2, curBal + (1 : Int64.int))
            val newHdr : SqliteFormat.db_header =
              {pageSize = #pageSize hdr,
               writeVersion = #writeVersion hdr,
               readVersion = #readVersion hdr,
               reservedSpace = #reservedSpace hdr,
               maxEmbeddedPayloadFrac = #maxEmbeddedPayloadFrac hdr,
               minEmbeddedPayloadFrac = #minEmbeddedPayloadFrac hdr,
               leafPayloadFrac = #leafPayloadFrac hdr,
               fileChangeCounter = #fileChangeCounter hdr,
               databaseSizePages = #databaseSizePages hdr,
               firstFreelistTrunk = #firstFreelistTrunk hdr,
               totalFreelistPages = #totalFreelistPages hdr,
               schemaCookie = #schemaCookie hdr,
               schemaFormat = #schemaFormat hdr,
               defaultCacheSize = #defaultCacheSize hdr,
               largestRootPage = #largestRootPage hdr,
               textEncoding = #textEncoding hdr,
               userVersion = #userVersion hdr + 1,
               incrementalVacuum = #incrementalVacuum hdr,
               applicationId = #applicationId hdr,
               versionValidFor = #versionValidFor hdr,
               sqliteVersionNumber = #sqliteVersionNumber hdr}
            val () = SqlitePager.setDbHeader (rp, newHdr)
            val () = SqlitePager.writePage (rp, 0w2, newPg2)
            val () = SqlitePager.commit rp
            val () =
              if i mod 7 = 6 then
                ignore (SqlitePager.checkpoint (rp, SqlitePager.CheckpointPassive))
              else ()
          in
            runeLoop (i + 1)
          end
      val () = runeLoop 0
      val msgPy = readLine c2pIn
      val () = check ("python concurrent writers finished", msgPy = "PY_DONE")
      val () = writeLine (p2cOut, "CHECK")
      val summary = readLine c2pIn
      val () = check ("python integrity_check=ok, bal=60, uv=22", summary = "OK:ok:60:22")

      val () = Posix.IO.close p2cOut
      val () = Posix.IO.close c2pIn
      val (_, st) = Posix.Process.waitpid (Posix.Process.W_CHILD pid, [])
      val () = check ("python child exited 0", st = Posix.Process.W_EXITED)

      val () = SqlitePager.beginRead rp
      val () = check ("rune final read sees bal=60",
        readLedgerBal (SqlitePager.getPage (rp, 0w2)) = (60 : Int64.int))
      val () = SqlitePager.endRead rp
      val () = SqlitePager.closePager rp
      val () = check ("rune last close removed -wal and -shm",
        not (SqliteVfs.fileExists (dv, dbPath ^ "-wal"))
        andalso not (SqliteVfs.fileExists (dv, dbPath ^ "-shm")))

      (* Post-close Python verification of the closed DB file *)
      val {infd = vIn, outfd = vOut} = Posix.IO.pipe ()
      val vOutStr = Int.toString (SysWord.toInt (Posix.FileSys.fdToWord vOut))
      val pyVerify = String.concatWith "\n"
        ["import os, sys, struct, sqlite3",
         "db_path, out_fd = sys.argv[1], int(sys.argv[2])",
         "c = sqlite3.connect(db_path)",
         "ic = c.execute('PRAGMA integrity_check').fetchall()[0][0]",
         "bal = struct.unpack('>q', c.execute('SELECT bal FROM ledger WHERE id = 1').fetchone()[0])[0]",
         "c.close()",
         "os.write(out_fd, f'{ic}:{bal}'.encode())"]
      val vPid =
        case Posix.Process.fork () of
          NONE =>
            (Posix.IO.close vIn;
             Posix.Process.execp ("python3", ["python3", "-c", pyVerify, dbPath, vOutStr])
             handle _ => Posix.Process.exit 0w127)
        | SOME p => p
      val () = Posix.IO.close vOut
      val vOutBytes = Posix.IO.readVec (vIn, 64)
      val () = Posix.IO.close vIn
      val (_, vst) = Posix.Process.waitpid (Posix.Process.W_CHILD vPid, [])
      val () = check ("post-close python verify exited 0", vst = Posix.Process.W_EXITED)
      val () = check ("post-close python integrity_check=ok, bal=60",
        Byte.bytesToString vOutBytes = "ok:60")

      val () = cleanupDisk (dv, dbPath)
    in
      ()
    end

  fun testReadOnlyUncheckpointedWal () =
    let
      val dv = SqliteVfs.diskVfs ()
      val base = OS.FileSys.tmpName ()
      val () = OS.FileSys.remove base handle OS.SysErr _ => ()
      val dbPath = base ^ "_wal_ro.db"
      val () = cleanupDisk (dv, dbPath)

      (* Writer commits uncheckpointed WAL frames and ends tx; aReadMark[1..4] remain unset *)
      val pw = SqlitePager.openPager (walCfg (dv, dbPath, 512, 0, 0))
      val () = SqlitePager.beginWrite pw
      val _ = SqlitePager.allocatePage pw
      val _ = SqlitePager.allocatePage pw
      val d1 = makeHeaderPage (512, 2, 2, 31337, 0w2)
      val d2 = mkPage (512, 2, 77)
      val () = SqlitePager.writePage (pw, 0w1, d1)
      val () = SqlitePager.writePage (pw, 0w2, d2)
      val () = SqlitePager.commit pw

      (* Read-only connection opens and reads uncheckpointed WAL frames cleanly *)
      val roCfg : SqlitePager.pager_config =
        {vfs = dv,
         path = dbPath,
         readOnly = true,
         create = false,
         pageSize = 512,
         cachePages = 8,
         journalMode = SqlitePager.JournalWal,
         synchronous = SqlitePager.SyncFull,
         lockingMode = SqlitePager.LockingNormal,
         walAutoCheckpoint = 0,
         busyTimeoutMs = 0}
      val pr = SqlitePager.openPager roCfg
      val () = SqlitePager.beginRead pr
      val () = check ("readOnly WAL pageCount = 2", SqlitePager.pageCount pr = 0w2)
      val () = check ("readOnly WAL reads header appId = 31337",
        #applicationId (SqlitePager.dbHeader pr) = 31337)
      val () = check ("readOnly WAL reads uncheckpointed page 2",
        SqlitePager.getPage (pr, 0w2) = d2)

      (* Writer commits another frame while readOnly holds its snapshot *)
      val () = SqlitePager.beginWrite pw
      val d2Next = mkPage (512, 2, 88)
      val () = SqlitePager.writePage (pw, 0w2, d2Next)
      val () = SqlitePager.commit pw
      val () = check ("readOnly WAL snapshot isolated during writer commit",
        SqlitePager.getPage (pr, 0w2) = d2)

      (* CheckpointFull is blocked by readOnly's read mark *)
      val ckBusy = SqlitePager.checkpoint (pw, SqlitePager.CheckpointFull)
      val () = check ("readOnly read mark blocks CheckpointFull", #busy ckBusy)

      (* After readOnly ends read, it can see new frame and CheckpointFull succeeds *)
      val () = SqlitePager.endRead pr
      val () = SqlitePager.beginRead pr
      val () = check ("readOnly WAL refreshes to new page 2",
        SqlitePager.getPage (pr, 0w2) = d2Next)
      val () = SqlitePager.endRead pr
      val () = SqlitePager.closePager pr

      val ckDone = SqlitePager.checkpoint (pw, SqlitePager.CheckpointFull)
      val () = check ("CheckpointFull succeeds after readOnly closed",
        not (#busy ckDone) andalso #checkpointedFrames ckDone = #logFrames ckDone)
      val () = SqlitePager.closePager pw
      val () = cleanupDisk (dv, dbPath)
    in
      ()
    end

  fun testWalSafetyRegressions () =
    let
      (* 1. Last WAL close with failing backfill must NOT delete -wal/-shm *)
      val (env, v) = SqliteVfs.simVfs (SqliteVfs.defaultSimConfig 0w919)
      val path = "/sim/wal_close_safe.db"
      val p1 = SqlitePager.openPager (walCfg (v, path, 512, 0, 0))
      val () = SqlitePager.beginWrite p1
      val _ = SqlitePager.allocatePage p1
      val _ = SqlitePager.allocatePage p1
      val d1 = makeHeaderPage (512, 2, 2, 1234, 0w2)
      val d2 = mkPage (512, 2, 44)
      val () = SqlitePager.writePage (p1, 0w1, d1)
      val () = SqlitePager.writePage (p1, 0w2, d2)
      val () = SqlitePager.commit p1
      val stNow = SqliteVfs.simStats env
      val () = SqliteVfs.simSetConfig (env,
        {seed = 0w919, sectorSize = 512, failAfterWrites = NONE,
         failAfterSyncs = SOME (#syncs stNow), ioErrorRatePpm = 0,
         shortReadRatePpm = 0, enospcLimitBytes = NONE,
         tearSectorOnCrash = false, reorderUnflushed = false})
      val () = SqlitePager.closePager p1
      val () = SqliteVfs.simSetConfig (env, SqliteVfs.defaultSimConfig 0w919)
      val () = check ("failed backfill on close preserved -wal",
        SqliteVfs.fileExists (v, path ^ "-wal"))
      val pRec = SqlitePager.openPager (walCfg (v, path, 512, 0, 0))
      val () = SqlitePager.beginRead pRec
      val () = check ("reopen after failed close backfill recovered page 2",
        SqlitePager.getPage (pRec, 0w2) = d2)
      val () = SqlitePager.endRead pRec

      (* 2. Read-only WAL connection on SimVfs reads uncheckpointed frames *)
      val roCfg : SqlitePager.pager_config =
        {vfs = v, path = path, readOnly = true, create = false,
         pageSize = 512, cachePages = 8, journalMode = SqlitePager.JournalWal,
         synchronous = SqlitePager.SyncFull, lockingMode = SqlitePager.LockingNormal,
         walAutoCheckpoint = 0, busyTimeoutMs = 0}
      val pRo = SqlitePager.openPager roCfg
      val () = SqlitePager.beginRead pRo
      val () = check ("SimVfs readOnly WAL reads uncheckpointed page 2",
        SqlitePager.getPage (pRo, 0w2) = d2)
      val () = SqlitePager.endRead pRo
      val () = SqlitePager.closePager pRo

      (* 3. CheckpointFull/Restart/Truncate return busy when writer holds WAL_WRITE_LOCK *)
      val pCk = SqlitePager.openPager (walCfg (v, path, 512, 0, 0))
      val () = SqlitePager.beginWrite pRec
      val () = check ("CheckpointFull busy while writer active",
        #busy (SqlitePager.checkpoint (pCk, SqlitePager.CheckpointFull)))
      val () = check ("CheckpointRestart busy while writer active",
        #busy (SqlitePager.checkpoint (pCk, SqlitePager.CheckpointRestart)))
      val () = check ("CheckpointTruncate busy while writer active",
        #busy (SqlitePager.checkpoint (pCk, SqlitePager.CheckpointTruncate)))
      val () = SqlitePager.rollback pRec
      val resOk = SqlitePager.checkpoint (pCk, SqlitePager.CheckpointTruncate)
      val () = check ("CheckpointTruncate succeeds once writer releases", not (#busy resOk))

      (* 4. Corrupt -shm hash slot (> 4062) does NOT cause OOB shmLoad32 *)
      val () = SqlitePager.beginWrite pRec
      val d2b = mkPage (512, 2, 55)
      val () = SqlitePager.writePage (pRec, 0w2, d2b)
      val () = SqlitePager.commit pRec
      val rawF = SqliteVfs.openFile (v, path, [SqliteVfs.ReadWrite, SqliteVfs.MainDb])
      val reg0 = SqliteVfs.shmMap (rawF, 0, 32768, false)
      val h99 = (99 * 383) mod 8192
      val badSlot = Word8Vector.fromList [0wx10, 0wx27] (* 10000 LE > 4062 *)
      val () = SqliteVfs.shmWrite (reg0, 16384 + h99 * 2, badSlot)
      val () = SqliteVfs.closeFile rawF
      val () = SqlitePager.beginRead pCk
      val pg99 = SqlitePager.getPage (pCk, 0w99)
      val () = check ("corrupt shm hash slot ignored safely without OOB",
        Word8Vector.length pg99 = 512)
      val () = SqlitePager.endRead pCk

      (* 5. WAL recovery stops cleanly at invalid pageNo = 0 frame *)
      val () = SqlitePager.closePager pCk
      val () = SqlitePager.beginWrite pRec
      val () = SqlitePager.writePage (pRec, 0w2, mkPage (512, 2, 66))
      val () = SqlitePager.commit pRec
      val () = SqliteVfs.simPowerCut env
      val wf = SqliteVfs.openFile (v, path ^ "-wal", [SqliteVfs.ReadWrite, SqliteVfs.Wal])
      val wsz = SqliteVfs.fileSize wf
      val whBytes = SqliteVfs.readAt (wf, Position.fromInt 0, 32)
      val whOpt = SqliteFormat.decodeWalHeader whBytes
      val () =
        case whOpt of
          NONE => check ("wal header valid before pgno=0 test", false)
        | SOME wh =>
            let
              val bigEnd = (#magic wh = SqliteFormat.walMagicBe)
              val stride = 24 + 512
              val nFrames = Position.toInt (Position.quot (Position.- (wsz, Position.fromInt 32), Position.fromInt stride))
              val lastOff = Position.fromInt (32 + (nFrames - 1) * stride)
              val lastBuf = SqliteVfs.readAt (wf, lastOff, stride)
              val lastFh = SqliteFormat.decodeWalFrameHeader (lastBuf, 0)
              val zeroPg = Word8Vector.tabulate (512, fn _ => 0w0)
              val pre = Word8Vector.fromList [0w0, 0w0, 0w0, 0w0, 0w0, 0w0, 0w0, 0wx63]
              val c1 = SqliteFormat.walChecksum (bigEnd, pre, 0, 8, (#checksum1 lastFh, #checksum2 lastFh))
              val (nc1, nc2) = SqliteFormat.walChecksum (bigEnd, zeroPg, 0, 512, c1)
              val badFh = SqliteFormat.encodeWalFrameHeader
                {pageNo = 0w0, dbSizeAfterCommit = 0w99,
                 salt1 = #salt1 wh, salt2 = #salt2 wh, checksum1 = nc1, checksum2 = nc2}
            in
              SqliteVfs.writeAt (wf, wsz, Word8Vector.concat [badFh, zeroPg]);
              SqliteVfs.sync (wf, SqliteVfs.SyncFull)
            end
      val () = SqliteVfs.closeFile wf
      val pAfter = SqlitePager.openPager (walCfg (v, path, 512, 0, 0))
      val () = SqlitePager.beginRead pAfter
      val () = check ("WAL recovery stops at pageNo=0 frame (pageCount stays 2)",
        SqlitePager.pageCount pAfter = 0w2)
      val () = SqlitePager.endRead pAfter
      val () = SqlitePager.closePager pAfter
    in
      ()
    end

  val tests =
    Test.describe "sqlite-wal"
      [Test.it "basic-commit-rollback-and-multi-region" testBasicCommitRollbackAndMultiRegion,
       Test.it "savepoints-in-wal" testSavepointsInWal,
       Test.it "snapshot-isolation-and-checkpoints" testSnapshotIsolationAndCheckpoints,
       Test.it "journal-mode-switching" testJournalModeSwitching,
       Test.it "sim-wal-crash-recovery" testSimWalCrashRecovery,
       Test.it "live-cross-process-python-sqlite" testLiveCrossProcessPythonSqlite,
       Test.it "read-only-uncheckpointed-wal" testReadOnlyUncheckpointedWal,
       Test.it "wal-safety-regressions" testWalSafetyRegressions]
end

structure SqliteWalMain = Main (struct val name = "sqlite-wal" val tests = SqliteWalTest.tests end)
val () = SqliteWalMain.main ()
