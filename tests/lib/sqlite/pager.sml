(* libraries: test/unit sqlite *)
(* Unit tests for lib/sqlite M4: SqlitePager, LRU cache, rollback journal modes,
   nested savepoints, hot-journal recovery, lock-byte skipping, and concurrency. *)
structure SqlitePagerTest =
struct
  val check = Expect.that

  fun mkPage (ps : int, tag : int, seed : int) : Word8Vector.vector =
    Word8Vector.tabulate (ps, fn i =>
      if i = 0 then Word8.fromInt (tag mod 256)
      else Word8.fromInt ((i * 31 + tag * 17 + seed) mod 251))

  fun makeHeaderPage (ps : int, appId : Int32.int) : Word8Vector.vector =
    let
      val hdr0 = SqliteFormat.defaultHeader {pageSize = ps, encoding = SqliteValue.Utf8}
      val hdr : SqliteFormat.db_header =
        {pageSize = #pageSize hdr0,
         writeVersion = #writeVersion hdr0,
         readVersion = #readVersion hdr0,
         reservedSpace = #reservedSpace hdr0,
         maxEmbeddedPayloadFrac = #maxEmbeddedPayloadFrac hdr0,
         minEmbeddedPayloadFrac = #minEmbeddedPayloadFrac hdr0,
         leafPayloadFrac = #leafPayloadFrac hdr0,
         fileChangeCounter = #fileChangeCounter hdr0,
         databaseSizePages = 0w1,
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
         versionValidFor = #versionValidFor hdr0,
         sqliteVersionNumber = #sqliteVersionNumber hdr0}
      val hb = SqliteFormat.encodeDbHeader hdr
    in
      Word8Vector.tabulate (ps, fn i =>
        if i < 100 then Word8Vector.sub (hb, i)
        else Word8.fromInt ((i + 7) mod 251))
    end

  fun expectPagerErr (label : string, pred : SqliteVfs.io_error_kind -> bool, f : unit -> 'a) : unit =
    let
      val ok =
        (ignore (f ()); false)
        handle SqlitePager.PagerError (k, _) => pred k
    in
      check (label, ok)
    end

  fun defaultCfg (v : SqliteVfs.vfs, path : string, mode : SqlitePager.journal_mode) : SqlitePager.pager_config =
    {vfs = v,
     path = path,
     readOnly = false,
     create = true,
     pageSize = 512,
     cachePages = 16,
     journalMode = mode,
     synchronous = SqlitePager.SyncFull,
     lockingMode = SqlitePager.LockingNormal,
     walAutoCheckpoint = 1000,
     busyTimeoutMs = 0}

  fun cleanupDisk (v : SqliteVfs.vfs, dbPath : string) : unit =
    (if SqliteVfs.fileExists (v, dbPath) then SqliteVfs.deleteFile (v, dbPath, false) else ();
     if SqliteVfs.fileExists (v, dbPath ^ "-journal") then SqliteVfs.deleteFile (v, dbPath ^ "-journal", false) else ();
     if SqliteVfs.fileExists (v, dbPath ^ "-subjournal") then SqliteVfs.deleteFile (v, dbPath ^ "-subjournal", false) else ())
    handle SqliteVfs.VfsError _ => ()

  fun testMultiPageAndAllModes (label : string, v : SqliteVfs.vfs, basePath : string, isDisk : bool) =
    let
      val modes =
        [(SqlitePager.JournalDelete, "delete"),
         (SqlitePager.JournalTruncate, "truncate"),
         (SqlitePager.JournalPersist, "persist"),
         (SqlitePager.JournalMemory, "memory"),
         (SqlitePager.JournalOff, "off")]
      fun runMode (mode, mname) =
        let
          val path = basePath ^ "_" ^ mname ^ ".db"
          val p = SqlitePager.openPager (defaultCfg (v, path, mode))
          val ps = SqlitePager.pageSize p
          val () = check (label ^ " " ^ mname ^ " pageSize 512", ps = 512)
          val () = check (label ^ " " ^ mname ^ " initial pageCount 0", SqlitePager.pageCount p = 0w0)
          val () = SqlitePager.beginWrite p
          val pg1 = SqlitePager.allocatePage p
          val pg2 = SqlitePager.allocatePage p
          val pg3 = SqlitePager.allocatePage p
          val () = check (label ^ " " ^ mname ^ " allocated 1,2,3", pg1 = 0w1 andalso pg2 = 0w2 andalso pg3 = 0w3)
          val d1 = makeHeaderPage (ps, 12345)
          val d2 = mkPage (ps, 2, 11)
          val d3 = mkPage (ps, 3, 22)
          val () = SqlitePager.writePage (p, pg1, d1)
          val () = SqlitePager.writePage (p, pg2, d2)
          val () = SqlitePager.writePage (p, pg3, d3)
          val () = SqlitePager.commit p
          val () = check (label ^ " " ^ mname ^ " pageCount 3", SqlitePager.pageCount p = 0w3)

          (* Check journal file disposition after commit *)
          val jPath = path ^ "-journal"
          val () =
            case mode of
              SqlitePager.JournalDelete =>
                check (label ^ " delete removes -journal", not (SqliteVfs.fileExists (v, jPath)))
            | SqlitePager.JournalTruncate =>
                let
                  val () = check (label ^ " truncate keeps -journal", SqliteVfs.fileExists (v, jPath))
                  val jf = SqliteVfs.openFile (v, jPath, [SqliteVfs.ReadOnly, SqliteVfs.MainJournal])
                  val sz = SqliteVfs.fileSize jf
                  val () = SqliteVfs.closeFile jf
                in
                  check (label ^ " truncate -journal size 0", sz = Position.fromInt 0)
                end
            | SqlitePager.JournalPersist =>
                let
                  val () = check (label ^ " persist keeps -journal", SqliteVfs.fileExists (v, jPath))
                  val jf = SqliteVfs.openFile (v, jPath, [SqliteVfs.ReadOnly, SqliteVfs.MainJournal])
                  val hb = SqliteVfs.readAt (jf, Position.fromInt 0, 28)
                  val () = SqliteVfs.closeFile jf
                in
                  check (label ^ " persist zeroes header magic",
                    SqliteFormat.decodeJournalHeader hb = NONE)
                end
            | SqlitePager.JournalMemory =>
                check (label ^ " memory creates no -journal", not (SqliteVfs.fileExists (v, jPath)))
            | SqlitePager.JournalOff =>
                check (label ^ " off creates no -journal", not (SqliteVfs.fileExists (v, jPath)))
            | SqlitePager.JournalWal => ()

          (* Modify and rollback *)
          val () = SqlitePager.beginWrite p
          val d2New = mkPage (ps, 99, 77)
          val pg4 = SqlitePager.allocatePage p
          val () = SqlitePager.writePage (p, pg2, d2New)
          val () = SqlitePager.writePage (p, pg4, mkPage (ps, 4, 88))
          val () = SqlitePager.rollback p
          val () = check (label ^ " " ^ mname ^ " rollback restores pageCount 3",
            SqlitePager.pageCount p = 0w3)

          (* Second shorter commit (especially important for JournalPersist tail sentinel) *)
          val () = SqlitePager.beginWrite p
          val d3b = mkPage (ps, 33, 55)
          val () = SqlitePager.writePage (p, pg3, d3b)
          val () = SqlitePager.commit p
          val () = SqlitePager.closePager p

          (* Reopen and verify persisted pages + header *)
          val p2 = SqlitePager.openPager (defaultCfg (v, path, mode))
          val () = SqlitePager.beginRead p2
          val () = check (label ^ " " ^ mname ^ " reopened pageCount 3", SqlitePager.pageCount p2 = 0w3)
          val () = check (label ^ " " ^ mname ^ " header appId",
            #applicationId (SqlitePager.dbHeader p2) = 12345)
          val () = check (label ^ " " ^ mname ^ " header fileChangeCounter bumped",
            #fileChangeCounter (SqlitePager.dbHeader p2) >= 0w2)
          val () = check (label ^ " " ^ mname ^ " page 2 matches d2", SqlitePager.getPage (p2, 0w2) = d2)
          val () = check (label ^ " " ^ mname ^ " page 3 matches d3b", SqlitePager.getPage (p2, 0w3) = d3b)
          val () = SqlitePager.endRead p2
          val () = SqlitePager.closePager p2
          val () = if isDisk then cleanupDisk (v, path) else ()
        in
          ()
        end
    in
      List.app runMode modes
    end

  fun testBackends () =
    let
      val dv = SqliteVfs.diskVfs ()
      val base = OS.FileSys.tmpName ()
      val () = OS.FileSys.remove base handle OS.SysErr _ => ()
      val () = testMultiPageAndAllModes ("disk", dv, base, true)
      val mv = SqliteVfs.memVfs ()
      val () = testMultiPageAndAllModes ("mem", mv, "/mem/pager_test", false)
      val (_, sv) = SqliteVfs.simVfs (SqliteVfs.defaultSimConfig 0w101)
      val () = testMultiPageAndAllModes ("sim", sv, "/sim/pager_test", false)
    in
      ()
    end

  fun testNestedSavepoints () =
    let
      val (_, v) = SqliteVfs.simVfs (SqliteVfs.defaultSimConfig 0w202)
      val p = SqlitePager.openPager (defaultCfg (v, "/sim/sp.db", SqlitePager.JournalDelete))
      val ps = SqlitePager.pageSize p
      val p1a = mkPage (ps, 1, 1)
      val p2a = mkPage (ps, 2, 1)
      val p3a = mkPage (ps, 3, 1)
      val () = SqlitePager.beginWrite p
      val _ = SqlitePager.allocatePage p
      val _ = SqlitePager.allocatePage p
      val _ = SqlitePager.allocatePage p
      val () = SqlitePager.writePage (p, 0w1, p1a)
      val () = SqlitePager.writePage (p, 0w2, p2a)
      val () = SqlitePager.writePage (p, 0w3, p3a)
      val () = SqlitePager.commit p

      (* Nested savepoints sp1 -> sp2 -> sp3 *)
      val () = SqlitePager.beginWrite p
      val sp1 = SqlitePager.savepoint p
      val p2b = mkPage (ps, 2, 2)
      val pg4 = SqlitePager.allocatePage p
      val p4b = mkPage (ps, 4, 2)
      val () = SqlitePager.writePage (p, 0w2, p2b)
      val () = SqlitePager.writePage (p, pg4, p4b)

      val sp2 = SqlitePager.savepoint p
      val p2c = mkPage (ps, 2, 3)
      val pg5 = SqlitePager.allocatePage p
      val () = SqlitePager.writePage (p, 0w2, p2c)
      val () = SqlitePager.writePage (p, pg5, mkPage (ps, 5, 3))

      val sp3 = SqlitePager.savepoint p
      val p3c = mkPage (ps, 3, 4)
      val pg6 = SqlitePager.allocatePage p
      val () = SqlitePager.writePage (p, 0w3, p3c)
      val () = SqlitePager.writePage (p, pg6, mkPage (ps, 6, 4))
      val () = check ("sp3 pageCount 6", SqlitePager.pageCount p = 0w6)

      (* Rollback to sp2 restores page 2=p2b, page 3=p3a, pageCount=4, keeps sp2 active *)
      val () = SqlitePager.rollbackToSavepoint (p, sp2)
      val () = check ("after rollbackTo sp2 pageCount 4", SqlitePager.pageCount p = 0w4)
      val () = check ("after rollbackTo sp2 page 2 = p2b", SqlitePager.getPage (p, 0w2) = p2b)
      val () = check ("after rollbackTo sp2 page 3 = p3a", SqlitePager.getPage (p, 0w3) = p3a)
      val () = expectPagerErr ("sp3 destroyed by rollbackTo sp2",
        fn _ => true,
        fn () => SqlitePager.releaseSavepoint (p, sp3))

      (* Write inside active sp2, then release sp2 into sp1 *)
      val p2d = mkPage (ps, 2, 5)
      val () = SqlitePager.writePage (p, 0w2, p2d)
      val () = SqlitePager.releaseSavepoint (p, sp2)
      val () = check ("after release sp2 page 2 = p2d", SqlitePager.getPage (p, 0w2) = p2d)

      (* Rollback to sp1 restores pageCount=3 and page 2=p2a *)
      val () = SqlitePager.rollbackToSavepoint (p, sp1)
      val () = check ("after rollbackTo sp1 pageCount 3", SqlitePager.pageCount p = 0w3)
      val () = check ("after rollbackTo sp1 page 2 = p2a", SqlitePager.getPage (p, 0w2) = p2a)
      val () = check ("after rollbackTo sp1 page 4 = p4b gone from count", SqlitePager.pageCount p = 0w3)

      (* New write inside sp1, release sp1, commit *)
      val p1b = mkPage (ps, 1, 9)
      val () = SqlitePager.writePage (p, 0w1, p1b)
      val () = SqlitePager.releaseSavepoint (p, sp1)
      val () = SqlitePager.commit p

      val () = SqlitePager.beginRead p
      val () = check ("final pageCount 3", SqlitePager.pageCount p = 0w3)
      val () = check ("final page 1 = p1b", SqlitePager.getPage (p, 0w1) = p1b)
      val () = check ("final page 2 = p2a", SqlitePager.getPage (p, 0w2) = p2a)
      val () = check ("final page 3 = p3a", SqlitePager.getPage (p, 0w3) = p3a)
      val () = SqlitePager.endRead p

      (* Large savepoint exceeding cachePages*2 triggers subjournal spill *)
      val () = SqlitePager.beginWrite p
      val spBig = SqlitePager.savepoint p
      fun allocMany i =
        if i >= 80 then ()
        else
          let val pg = SqlitePager.allocatePage p
          in SqlitePager.writePage (p, pg, mkPage (ps, i, 77)); allocMany (i + 1)
          end
      val () = allocMany 0
      fun modExisting i =
        if i > 75 then ()
        else (SqlitePager.writePage (p, Word32.fromInt i, mkPage (ps, i, 99)); modExisting (i + 1))
      val () = modExisting 1
      val () = SqlitePager.rollbackToSavepoint (p, spBig)
      val () = check ("subjournal rollback restores pageCount 3", SqlitePager.pageCount p = 0w3)
      val () = check ("subjournal rollback restores page 1", SqlitePager.getPage (p, 0w1) = p1b)
      val () = SqlitePager.releaseSavepoint (p, spBig)
      val () = SqlitePager.commit p
      val () = SqlitePager.closePager p
    in
      ()
    end

  fun testHotJournalRecovery () =
    let
      (* 1. Power cut during DB writes AFTER journal sync (torn + reordered sectors) *)
      val (env, v) = SqliteVfs.simVfs (SqliteVfs.defaultSimConfig 0w303)
      val path = "/sim/crash.db"
      val p1 = SqlitePager.openPager (defaultCfg (v, path, SqlitePager.JournalDelete))
      val ps = SqlitePager.pageSize p1
      val orig1 = makeHeaderPage (ps, 777)
      val orig2 = mkPage (ps, 2, 10)
      val orig3 = mkPage (ps, 3, 20)
      val () = SqlitePager.beginWrite p1
      val _ = SqlitePager.allocatePage p1
      val _ = SqlitePager.allocatePage p1
      val _ = SqlitePager.allocatePage p1
      val () = SqlitePager.writePage (p1, 0w1, orig1)
      val () = SqlitePager.writePage (p1, 0w2, orig2)
      val () = SqlitePager.writePage (p1, 0w3, orig3)
      val () = SqlitePager.commit p1
      val () = SqlitePager.closePager p1

      (* Now start Tx2, modify pages 1..3 + allocate page 4, fail during DB sync (after 2 journal syncs) *)
      val st0 = SqliteVfs.simStats env
      val cfgFail =
        {seed = 0w303,
         sectorSize = 512,
         failAfterWrites = NONE,
         failAfterSyncs = SOME (#syncs st0 + 2),
         ioErrorRatePpm = 0,
         shortReadRatePpm = 0,
         enospcLimitBytes = NONE,
         tearSectorOnCrash = true,
         reorderUnflushed = true}
      val () = SqliteVfs.simSetConfig (env, cfgFail)
      val p2 = SqlitePager.openPager (defaultCfg (v, path, SqlitePager.JournalDelete))
      val () = SqlitePager.beginWrite p2
      val () = SqlitePager.writePage (p2, 0w1, makeHeaderPage (ps, 888))
      val () = SqlitePager.writePage (p2, 0w2, mkPage (ps, 2, 99))
      val _ = SqlitePager.allocatePage p2
      val commitFailed =
        (SqlitePager.commit p2; false)
        handle SqlitePager.PagerError (SqliteVfs.IoFsync, _) => true
      val () = check ("tx2 commit hit injected IoFsync before DB sync", commitFailed)

      (* Simulate sudden power cut! Journal is durable; DB has torn/reordered partial writes *)
      val () = SqliteVfs.simPowerCut env
      val () = SqliteVfs.simSetConfig (env, SqliteVfs.defaultSimConfig 0w303)
      val () = check ("hot journal present on disk after crash",
        SqliteVfs.fileExists (v, path ^ "-journal"))

      (* Reopen and verify hot-journal recovery restores exact pre-tx state *)
      val p3 = SqlitePager.openPager (defaultCfg (v, path, SqlitePager.JournalDelete))
      val () = check ("hot journal deleted after recovery",
        not (SqliteVfs.fileExists (v, path ^ "-journal")))
      val () = SqlitePager.beginRead p3
      val () = check ("recovered pageCount = 3", SqlitePager.pageCount p3 = 0w3)
      val () = check ("recovered appId = 777", #applicationId (SqlitePager.dbHeader p3) = 777)
      val () = check ("recovered page 2 matches orig2", SqlitePager.getPage (p3, 0w2) = orig2)
      val () = check ("recovered page 3 matches orig3", SqlitePager.getPage (p3, 0w3) = orig3)
      val () = SqlitePager.endRead p3
      val () = SqlitePager.closePager p3

      (* 2. Power cut BEFORE journal sync drops volatile journal and keeps DB intact *)
      val p4 = SqlitePager.openPager (defaultCfg (v, path, SqlitePager.JournalDelete))
      val () = SqlitePager.beginWrite p4
      val () = SqlitePager.writePage (p4, 0w2, mkPage (ps, 2, 123))
      val () = SqliteVfs.simPowerCut env
      val p5 = SqlitePager.openPager (defaultCfg (v, path, SqlitePager.JournalDelete))
      val () = SqlitePager.beginRead p5
      val () = check ("pre-sync crash leaves page 2 intact", SqlitePager.getPage (p5, 0w2) = orig2)
      val () = SqlitePager.endRead p5
      val () = SqlitePager.closePager p5

      (* 3. Crash sweep across SyncFull journal update and commit point *)
      val p6 = SqlitePager.openPager (defaultCfg (v, path, SqlitePager.JournalPersist))
      val () = SqlitePager.beginWrite p6
      val () = SqlitePager.truncatePages (p6, 0w2)
      val () = SqlitePager.writePage (p6, 0w2, mkPage (ps, 2, 200))
      val st1 = SqliteVfs.simStats env
      val () = SqliteVfs.simSetConfig (env,
        {seed = 0w303, sectorSize = 512, failAfterWrites = NONE,
         failAfterSyncs = SOME (#syncs st1 + 1), ioErrorRatePpm = 0,
         shortReadRatePpm = 0, enospcLimitBytes = NONE,
         tearSectorOnCrash = true, reorderUnflushed = true})
      val hit2 =
        (SqlitePager.commit p6; false)
        handle SqlitePager.PagerError (SqliteVfs.IoFsync, _) => true
      val () = check ("persist tx hit injected IoFsync after 1st journal sync (pageCount=~1)", hit2)
      val () = SqliteVfs.simPowerCut env
      val () = SqliteVfs.simSetConfig (env, SqliteVfs.defaultSimConfig 0w303)
      val p7 = SqlitePager.openPager (defaultCfg (v, path, SqlitePager.JournalDelete))
      val () = SqlitePager.beginRead p7
      val () = check ("streaming pageCount=~1 hot journal restored pageCount 3", SqlitePager.pageCount p7 = 0w3)
      val () = check ("streaming hot journal restored page 2", SqlitePager.getPage (p7, 0w2) = orig2)
      val () = check ("streaming hot journal restored page 3", SqlitePager.getPage (p7, 0w3) = orig3)
      val () = SqlitePager.endRead p7
      val () = SqlitePager.closePager p7

      (* 4. Active writer with -journal must NOT be recovered as hot journal by reader *)
      val pw = SqlitePager.openPager (defaultCfg (v, path, SqlitePager.JournalDelete))
      val pr = SqlitePager.openPager (defaultCfg (v, path, SqlitePager.JournalDelete))
      val () = SqlitePager.beginWrite pw
      val () = SqlitePager.writePage (pw, 0w2, mkPage (ps, 2, 222))
      val () = SqlitePager.beginRead pr
      val () = check ("active writer journal stays intact while reader reads",
        SqliteVfs.fileExists (v, path ^ "-journal"))
      val () = check ("reader sees pre-commit page 2", SqlitePager.getPage (pr, 0w2) = orig2)
      val () = SqlitePager.endRead pr
      val () = SqlitePager.commit pw
      val () = SqlitePager.closePager pr
      val () = SqlitePager.closePager pw
    in
      ()
    end

  fun testLruEvictionAndSpill () =
    let
      val (_, v) = SqliteVfs.simVfs (SqliteVfs.defaultSimConfig 0w404)
      val path = "/sim/lru.db"
      val cfg0 =
        {vfs = v, path = path, readOnly = false, create = true,
         pageSize = 512, cachePages = 2, journalMode = SqlitePager.JournalDelete,
         synchronous = SqlitePager.SyncFull, lockingMode = SqlitePager.LockingNormal,
         walAutoCheckpoint = 1000, busyTimeoutMs = 0}
      val p1 = SqlitePager.openPager cfg0
      val ps = SqlitePager.pageSize p1
      val () = SqlitePager.beginWrite p1
      val _ = SqlitePager.allocatePage p1
      val _ = SqlitePager.allocatePage p1
      val _ = SqlitePager.allocatePage p1
      val _ = SqlitePager.allocatePage p1
      val () = SqlitePager.writePage (p1, 0w1, mkPage (ps, 1, 1))
      val () = SqlitePager.writePage (p1, 0w2, mkPage (ps, 2, 1))
      val () = SqlitePager.writePage (p1, 0w3, mkPage (ps, 3, 1))
      val () = SqlitePager.writePage (p1, 0w4, mkPage (ps, 4, 1))
      val () = SqlitePager.commit p1
      val () = check ("initial 4-page spill commit ok", SqlitePager.pageCount p1 = 0w4)

      (* Clean LRU eviction under read *)
      val () = SqlitePager.beginRead p1
      val _ = SqlitePager.getPage (p1, 0w1)
      val _ = SqlitePager.getPage (p1, 0w2)
      val _ = SqlitePager.getPage (p1, 0w3)
      val _ = SqlitePager.getPage (p1, 0w4)
      val () = SqlitePager.setCachePages (p1, 1)
      val () = check ("clean read after shrink cachePages=1", SqlitePager.getPage (p1, 0w2) = mkPage (ps, 2, 1))
      val () = SqlitePager.setCachePages (p1, 2)
      val () = SqlitePager.endRead p1

      (* Spill blocked by concurrent reader -> LockPending -> IoBusy, then succeeds after reader ends *)
      val p2 = SqlitePager.openPager cfg0
      val p3 = SqlitePager.openPager cfg0
      val () = SqlitePager.beginRead p2
      val () = SqlitePager.beginWrite p1
      val () = SqlitePager.writePage (p1, 0w1, mkPage (ps, 1, 50))
      val () = SqlitePager.writePage (p1, 0w2, mkPage (ps, 2, 50))
      val () = expectPagerErr ("spill blocked by reader p2 -> IoBusy (enters LockPending)",
        fn SqliteVfs.IoBusy => true | _ => false,
        fn () => SqlitePager.writePage (p1, 0w3, mkPage (ps, 3, 50)))
      (* New reader p3 is blocked by p1's LockPending *)
      val () = expectPagerErr ("new reader p3 blocked by LockPending",
        fn SqliteVfs.IoBusy => true | _ => false,
        fn () => SqlitePager.beginRead p3)
      (* Existing reader p2 finishes -> p1 can now spill and commit *)
      val () = SqlitePager.endRead p2
      val () = SqlitePager.writePage (p1, 0w3, mkPage (ps, 3, 50))
      val () = SqlitePager.writePage (p1, 0w4, mkPage (ps, 4, 50))
      val () = SqlitePager.commit p1
      val () = SqlitePager.beginRead p3
      val () = check ("p3 reads spilled+committed page 1", SqlitePager.getPage (p3, 0w1) = mkPage (ps, 1, 50))
      val () = check ("p3 reads spilled+committed page 4", SqlitePager.getPage (p3, 0w4) = mkPage (ps, 4, 50))
      val () = SqlitePager.endRead p3

      (* B55 mixed clean + dirty LRU eviction with cachePages = 3 *)
      val () = SqlitePager.setCachePages (p1, 3)
      val () = SqlitePager.beginWrite p1
      val _ = SqlitePager.getPage (p1, 0w1)
      val () = SqlitePager.writePage (p1, 0w2, mkPage (ps, 2, 77))
      val () = SqlitePager.writePage (p1, 0w3, mkPage (ps, 3, 77))
      val () = SqlitePager.writePage (p1, 0w4, mkPage (ps, 4, 77))
      val () = SqlitePager.commit p1
      val () = SqlitePager.beginRead p1
      val () = check ("B55 mixed clean/dirty LRU preserves page 2", SqlitePager.getPage (p1, 0w2) = mkPage (ps, 2, 77))
      val () = check ("B55 mixed clean/dirty LRU preserves page 4", SqlitePager.getPage (p1, 0w4) = mkPage (ps, 4, 77))
      val () = SqlitePager.endRead p1

      val () = SqlitePager.closePager p1
      val () = SqlitePager.closePager p2
      val () = SqlitePager.closePager p3
    in
      ()
    end

  fun testLockBytePageSkipping () =
    let
      (* On SimVfs with 4096-byte pages: P_lock = (0x40000000 div 4096) + 1 = 262145 *)
      val (_, sv) = SqliteVfs.simVfs (SqliteVfs.defaultSimConfig 0w505)
      val cfgSim =
        {vfs = sv, path = "/sim/lockbyte.db", readOnly = false, create = true,
         pageSize = 4096, cachePages = 8, journalMode = SqlitePager.JournalDelete,
         synchronous = SqlitePager.SyncFull, lockingMode = SqlitePager.LockingNormal,
         walAutoCheckpoint = 1000, busyTimeoutMs = 0}
      val p = SqlitePager.openPager cfgSim
      val ps = SqlitePager.pageSize p
      val () = SqlitePager.beginWrite p
      val dBefore = mkPage (ps, 10, 1)
      val () = SqlitePager.writePage (p, 0w262144, dBefore)
      val nextPg = SqlitePager.allocatePage p
      val () = check ("sim allocatePage skips 262145 -> 262146", nextPg = 0w262146)
      val dAfter = mkPage (ps, 11, 2)
      val () = SqlitePager.writePage (p, nextPg, dAfter)
      val () = expectPagerErr ("sim writePage rejects lock-byte page 262145",
        fn SqliteVfs.IoCorrupt => true | _ => false,
        fn () => SqlitePager.writePage (p, 0w262145, dAfter))
      val () = expectPagerErr ("sim getPage rejects lock-byte page 262145",
        fn SqliteVfs.IoCorrupt => true | _ => false,
        fn () => SqlitePager.getPage (p, 0w262145))
      val () = SqlitePager.commit p
      val () = SqlitePager.closePager p

      val pRe = SqlitePager.openPager cfgSim
      val () = SqlitePager.beginRead pRe
      val () = check ("sim pageCount 262146", SqlitePager.pageCount pRe = 0w262146)
      val () = check ("sim read 262144", SqlitePager.getPage (pRe, 0w262144) = dBefore)
      val () = check ("sim read 262146", SqlitePager.getPage (pRe, 0w262146) = dAfter)
      val () = SqlitePager.endRead pRe
      val () = SqlitePager.closePager pRe

      (* Also verify sparse 1 GiB page skipping on DiskVfs *)
      val dv = SqliteVfs.diskVfs ()
      val base = OS.FileSys.tmpName ()
      val () = OS.FileSys.remove base handle OS.SysErr _ => ()
      val dPath = base ^ "_lockbyte.db"
      val cfgDisk =
        {vfs = dv, path = dPath, readOnly = false, create = true,
         pageSize = 4096, cachePages = 8, journalMode = SqlitePager.JournalDelete,
         synchronous = SqlitePager.SyncFull, lockingMode = SqlitePager.LockingNormal,
         walAutoCheckpoint = 1000, busyTimeoutMs = 0}
      val dp = SqlitePager.openPager cfgDisk
      val () = SqlitePager.beginWrite dp
      val () = SqlitePager.writePage (dp, 0w262144, dBefore)
      val dNext = SqlitePager.allocatePage dp
      val () = check ("disk allocatePage skips 262145 -> 262146", dNext = 0w262146)
      val () = SqlitePager.writePage (dp, dNext, dAfter)
      val () = SqlitePager.commit dp
      val () = SqlitePager.beginRead dp
      val () = check ("disk read 262146", SqlitePager.getPage (dp, 0w262146) = dAfter)
      val () = SqlitePager.endRead dp
      val () = SqlitePager.closePager dp
      val () = cleanupDisk (dv, dPath)
    in
      ()
    end

  fun testConcurrencySyncAndExclusive () =
    let
      (* Concurrent writer IoBusy + busyTimeoutMs backoff *)
      val (env, v) = SqliteVfs.simVfs (SqliteVfs.defaultSimConfig 0w606)
      val path = "/sim/conc.db"
      val p1 = SqlitePager.openPager (defaultCfg (v, path, SqlitePager.JournalDelete))
      val cfgBusy =
        {vfs = v, path = path, readOnly = false, create = true,
         pageSize = 512, cachePages = 8, journalMode = SqlitePager.JournalDelete,
         synchronous = SqlitePager.SyncFull, lockingMode = SqlitePager.LockingNormal,
         walAutoCheckpoint = 1000, busyTimeoutMs = 25}
      val p2 = SqlitePager.openPager cfgBusy
      val () = SqlitePager.beginWrite p1
      val () = expectPagerErr ("p2 beginWrite blocked by p1 LockReserved after backoff",
        fn SqliteVfs.IoBusy => true | _ => false,
        fn () => SqlitePager.beginWrite p2)
      val () = SqlitePager.rollback p1

      (* Synchronous modes: SyncOff (0 syncs) vs SyncNormal vs SyncFull *)
      val stA = SqliteVfs.simStats env
      val () = SqlitePager.setSynchronous (p1, SqlitePager.SyncOff)
      val () = SqlitePager.beginWrite p1
      val pg = SqlitePager.allocatePage p1
      val () = SqlitePager.writePage (p1, pg, mkPage (512, 1, 1))
      val () = SqlitePager.commit p1
      val stB = SqliteVfs.simStats env
      val () = check ("SyncOff uses 0 syncs", #syncs stB - #syncs stA = 0)

      val () = SqlitePager.setSynchronous (p1, SqlitePager.SyncFull)
      val () = SqlitePager.beginWrite p1
      val () = SqlitePager.writePage (p1, pg, mkPage (512, 1, 2))
      val () = SqlitePager.commit p1
      val stC = SqliteVfs.simStats env
      val () = check ("SyncFull uses >= 3 syncs (2 journal + 1 db)", #syncs stC - #syncs stB >= 3)

      (* LockingExclusive holds lock across commit until LockingNormal *)
      val _ = SqlitePager.setLockingMode (p1, SqlitePager.LockingExclusive)
      val () = SqlitePager.beginWrite p1
      val () = SqlitePager.writePage (p1, pg, mkPage (512, 1, 3))
      val () = SqlitePager.commit p1
      val () = expectPagerErr ("p2 blocked even after commit under LockingExclusive",
        fn SqliteVfs.IoBusy => true | _ => false,
        fn () => SqlitePager.beginRead p2)
      val _ = SqlitePager.setLockingMode (p1, SqlitePager.LockingNormal)
      val () = SqlitePager.beginRead p2
      val () = check ("p2 reads after p1 returns to LockingNormal",
        SqlitePager.getPage (p2, pg) = mkPage (512, 1, 3))
      val () = SqlitePager.endRead p2
      val () = SqlitePager.closePager p1
      val () = SqlitePager.closePager p2
    in
      ()
    end

  fun testPagerAndBackupRegressions () =
    let
      (* 1. Savepoint + truncatePages preserves dirty pre-savepoint page *)
      val (env, v) = SqliteVfs.simVfs (SqliteVfs.defaultSimConfig 0w707)
      val path = "/sim/sp_trunc.db"
      val p = SqlitePager.openPager (defaultCfg (v, path, SqlitePager.JournalDelete))
      val ps = SqlitePager.pageSize p
      val () = SqlitePager.beginWrite p
      val _ = SqlitePager.allocatePage p
      val _ = SqlitePager.allocatePage p
      val _ = SqlitePager.allocatePage p
      val () = SqlitePager.writePage (p, 0w1, makeHeaderPage (ps, 10))
      val () = SqlitePager.writePage (p, 0w2, mkPage (ps, 2, 1))
      val () = SqlitePager.writePage (p, 0w3, mkPage (ps, 3, 1))
      val () = SqlitePager.commit p

      (* Check versionValidFor and databaseSizePages stay synced on commit *)
      val () = SqlitePager.beginRead p
      val hCommit = SqlitePager.dbHeader p
      val () = check ("commit syncs versionValidFor = fileChangeCounter",
        #versionValidFor hCommit = #fileChangeCounter hCommit)
      val () = check ("commit syncs databaseSizePages = pageCount",
        #databaseSizePages hCommit = 0w3)
      val () = SqlitePager.endRead p

      val () = SqlitePager.beginWrite p
      val p3DirtyPreSp = mkPage (ps, 3, 42)
      val () = SqlitePager.writePage (p, 0w3, p3DirtyPreSp)
      val sp = SqlitePager.savepoint p
      val () = SqlitePager.truncatePages (p, 0w1)
      val () = check ("truncated to 1 page inside savepoint", SqlitePager.pageCount p = 0w1)
      val () = SqlitePager.rollbackToSavepoint (p, sp)
      val () = check ("rollbackToSavepoint restored pageCount = 3", SqlitePager.pageCount p = 0w3)
      val () = check ("rollbackToSavepoint restored dirty pre-savepoint page 3",
        SqlitePager.getPage (p, 0w3) = p3DirtyPreSp)
      val () = SqlitePager.releaseSavepoint (p, sp)
      val () = SqlitePager.commit p

      (* 2. Cache spill past origDbSizePages + savepoint rollback truncates disk file at commit *)
      val () = SqlitePager.setCachePages (p, 2)
      val () = SqlitePager.beginWrite p
      val spSpill = SqlitePager.savepoint p
      val pg4 = SqlitePager.allocatePage p
      val pg5 = SqlitePager.allocatePage p
      val pg6 = SqlitePager.allocatePage p
      val () = SqlitePager.writePage (p, pg4, mkPage (ps, 4, 1))
      val () = SqlitePager.writePage (p, pg5, mkPage (ps, 5, 1))
      val () = SqlitePager.writePage (p, pg6, mkPage (ps, 6, 1))
      val () = SqlitePager.rollbackToSavepoint (p, spSpill)
      val () = SqlitePager.releaseSavepoint (p, spSpill)
      val () = SqlitePager.commit p
      val fChk = SqliteVfs.openFile (v, path, [SqliteVfs.ReadOnly])
      val szAfterSpill = SqliteVfs.fileSize fChk
      val () = SqliteVfs.closeFile fChk
      val () = check ("commit truncates spilled trailing pages after savepoint rollback",
        szAfterSpill = Position.fromInt (3 * ps))
      val () = SqlitePager.closePager p

      (* 3. Crafted hot journal with huge initialDbPages must NOT extend DB file *)
      val jHuge = SqliteVfs.openFile (v, path ^ "-journal", [SqliteVfs.ReadWrite, SqliteVfs.Create, SqliteVfs.MainJournal])
      val jHdrBytes = SqliteFormat.encodeJournalHeader
        {pageCount = 0, nonce = 0w1, initialDbPages = 0wx7FFFFFFF,
         sectorSize = 0w512, pageSize = Word32.fromInt ps}
      val () = SqliteVfs.writeAt (jHuge, Position.fromInt 0, jHdrBytes)
      val () = SqliteVfs.sync (jHuge, SqliteVfs.SyncFull)
      val () = SqliteVfs.closeFile jHuge
      val pRec = SqlitePager.openPager (defaultCfg (v, path, SqlitePager.JournalDelete))
      val () = check ("crafted hot journal huge initialDbPages did not extend DB",
        SqlitePager.pageCount pRec = 0w3)
      val () = SqlitePager.closePager pRec

      (* 4. beginRead failure on corrupt header must NOT leak LockShared *)
      val badPath = "/sim/corrupt_hdr.db"
      val bf = SqliteVfs.openFile (v, badPath, [SqliteVfs.ReadWrite, SqliteVfs.Create])
      val badPg = Word8Vector.tabulate (512, fn i =>
        if i < 16 then Word8.fromInt (Char.ord (String.sub (SqliteFormat.headerMagic, i)))
        else 0w0)
      val () = SqliteVfs.writeAt (bf, Position.fromInt 0, badPg)
      val () = SqliteVfs.sync (bf, SqliteVfs.SyncFull)
      val () = SqliteVfs.closeFile bf
      val pBad = SqlitePager.openPager
        {vfs = v, path = badPath, readOnly = false, create = false,
         pageSize = 512, cachePages = 4, journalMode = SqlitePager.JournalDelete,
         synchronous = SqlitePager.SyncFull, lockingMode = SqlitePager.LockingNormal,
         walAutoCheckpoint = 0, busyTimeoutMs = 0}
        handle SqlitePager.PagerError _ =>
          (* openPager itself catches bad header; verify file has no leaked locks *)
          let
            val probe = SqliteVfs.openFile (v, badPath, [SqliteVfs.ReadWrite])
            val gotEx = SqliteVfs.lock (probe, SqliteVfs.LockExclusive)
            val () = SqliteVfs.closeFile probe
          in
            check ("failed openPager did not leak lock", gotEx);
            SqlitePager.openPager (defaultCfg (v, path, SqlitePager.JournalDelete))
          end
      val () = SqlitePager.closePager pBad

      (* 5. SqliteBackup: reject self-backup, handle Int.maxInt step, release lock on commit failure *)
      val srcP = SqlitePager.openPager (defaultCfg (v, path, SqlitePager.JournalDelete))
      val dstP = SqlitePager.openPager (defaultCfg (v, "/sim/bak_dst.db", SqlitePager.JournalDelete))
      val () = expectPagerErr ("backup rejects self-backup src = dest",
        fn _ => true,
        fn () => SqliteBackup.init {dest = srcP, src = srcP})
      val bMax = SqliteBackup.init {dest = dstP, src = srcP}
      val stMax = SqliteBackup.step (bMax, Option.valOf Int.maxInt)
      val () = check ("backup step(Int.maxInt) succeeds without Overflow",
        case stMax of SqliteBackup.Done {pageCount} => pageCount = 3 | _ => false)
      val () = SqliteBackup.finish bMax

      (* Backup finish commit failure releases write lock on dest *)
      val dstP2 = SqlitePager.openPager (defaultCfg (v, "/sim/bak_dst2.db", SqlitePager.JournalDelete))
      val bFail = SqliteBackup.init {dest = dstP2, src = srcP}
      val _ = SqliteBackup.step (bFail, ~1)
      val stNow = SqliteVfs.simStats env
      val () = SqliteVfs.simSetConfig (env,
        {seed = 0w707, sectorSize = 512, failAfterWrites = NONE,
         failAfterSyncs = SOME (#syncs stNow), ioErrorRatePpm = 0,
         shortReadRatePpm = 0, enospcLimitBytes = NONE,
         tearSectorOnCrash = false, reorderUnflushed = false})
      val () = expectPagerErr ("backup finish surfaces IoFsync",
        fn SqliteVfs.IoFsync => true | _ => false,
        fn () => SqliteBackup.finish bFail)
      val () = SqliteVfs.simSetConfig (env, SqliteVfs.defaultSimConfig 0w707)
      val dstOther = SqlitePager.openPager (defaultCfg (v, "/sim/bak_dst2.db", SqlitePager.JournalDelete))
      val () = SqlitePager.beginWrite dstOther
      val () = SqlitePager.rollback dstOther
      val () = check ("backup failed finish released write lock on dest", true)
      val () = SqlitePager.closePager dstOther
      val () = SqlitePager.closePager dstP2
      val () = SqlitePager.closePager dstP
      val () = SqlitePager.closePager srcP
    in
      ()
    end

  val tests =
    Test.describe "sqlite-pager"
      [Test.it "backends-and-journal-modes" testBackends,
       Test.it "nested-savepoints" testNestedSavepoints,
       Test.it "hot-journal-recovery" testHotJournalRecovery,
       Test.it "lru-eviction-and-spill" testLruEvictionAndSpill,
       Test.it "lock-byte-page-skipping" testLockBytePageSkipping,
       Test.it "concurrency-sync-and-exclusive" testConcurrencySyncAndExclusive,
       Test.it "pager-and-backup-regressions" testPagerAndBackupRegressions]
end

structure SqlitePagerMain = Main (struct val name = "sqlite-pager" val tests = SqlitePagerTest.tests end)
val () = SqlitePagerMain.main ()
