(* libraries: test/unit sqlite *)
(* Unit tests for lib/sqlite M3: SqliteVfs (DiskVfs, MemVfs, SimVfs). *)
structure SqliteVfsTest =
struct
  val check = Expect.that

  fun mkBytes (len : int, byteVal : Word8.word) : Word8Vector.vector =
    Word8Vector.tabulate (len, fn _ => byteVal)

  fun mkPattern (len : int, seed : int) : Word8Vector.vector =
    Word8Vector.tabulate (len, fn i => Word8.fromInt ((i * 37 + seed) mod 251))

  fun expectVfsErr (label : string, pred : SqliteVfs.io_error_kind -> bool, f : unit -> 'a) : unit =
    let
      val ok =
        (ignore (f ()); false)
        handle SqliteVfs.VfsError (k, _) => pred k
    in
      check (label, ok)
    end

  fun testDiskBasicAndCloseHazard () =
    let
      val v = SqliteVfs.diskVfs ()
      val base = OS.FileSys.tmpName ()
      val () = OS.FileSys.remove base handle OS.SysErr _ => ()
      val dbPath = base ^ ".db"
      val canon = SqliteVfs.fullPath (v, dbPath)
      val f1 = SqliteVfs.openFile (v, dbPath, [SqliteVfs.ReadWrite, SqliteVfs.Create, SqliteVfs.MainDb])
      val () = check ("disk fileExists true", SqliteVfs.fileExists (v, dbPath))
      val () = check ("disk fullPath absolute", OS.Path.isAbsolute canon)
      val payload = Byte.stringToBytes "SQLite format 3\000hello"
      val () = SqliteVfs.writeAt (f1, Position.fromInt 0, payload)
      val () = SqliteVfs.sync (f1, SqliteVfs.SyncFull)
      val () = check ("disk fileSize", SqliteVfs.fileSize f1 = Position.fromInt (Word8Vector.length payload))
      val rd = SqliteVfs.readAt (f1, Position.fromInt 0, 64)
      val () = check ("disk readAt zero-fills past EOF",
        Word8Vector.length rd = 64
        andalso Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (rd, 0, SOME 16))) = "SQLite format 3\000"
        andalso Word8Vector.sub (rd, 63) = 0w0)

      (* Intra-process 5-state lock protocol + close-drops-all-locks hazard check *)
      val f2 = SqliteVfs.openFile (v, dbPath, [SqliteVfs.ReadWrite, SqliteVfs.MainDb])
      val f3 = SqliteVfs.openFile (v, dbPath, [SqliteVfs.ReadWrite, SqliteVfs.MainDb])
      val () = check ("disk f1 LockShared", SqliteVfs.lock (f1, SqliteVfs.LockShared))
      val () = check ("disk f2 LockShared", SqliteVfs.lock (f2, SqliteVfs.LockShared))
      val () = check ("disk f3 LockShared", SqliteVfs.lock (f3, SqliteVfs.LockShared))
      (* Close f2 while f1 and f3 still hold LockShared: must defer close(fd) so OS lock stays intact! *)
      val () = SqliteVfs.closeFile f2

      (* Cross-process check via Posix.Process.fork that parent's OS SHARED lock survived closeFile f2 *)
      val {infd = c2pIn, outfd = c2pOut} = Posix.IO.pipe ()
      val childBlocked =
        case Posix.Process.fork () of
          NONE =>
            (Posix.IO.close c2pIn;
             let
               val cv = SqliteVfs.diskVfs ()
               val cf = SqliteVfs.openFile (cv, dbPath, [SqliteVfs.ReadWrite, SqliteVfs.MainDb])
               val gotS = SqliteVfs.lock (cf, SqliteVfs.LockShared)
               val gotE = SqliteVfs.lock (cf, SqliteVfs.LockExclusive)
               val () = SqliteVfs.unlock (cf, SqliteVfs.LockNone)
               val () = SqliteVfs.closeFile cf
               val code = if gotS andalso not gotE then "B" else "U"
               val _ = Posix.IO.writeVec (c2pOut, Word8VectorSlice.full (Byte.stringToBytes code))
             in
               Posix.IO.close c2pOut;
               TextIO.flushOut TextIO.stdOut;
               Posix.Process.exit 0w0
             end
             handle _ =>
               (ignore (Posix.IO.writeVec (c2pOut, Word8VectorSlice.full (Byte.stringToBytes "E")));
                Posix.Process.exit 0w1))
        | SOME pid =>
            let
              val () = Posix.IO.close c2pOut
              val resVec = Posix.IO.readVec (c2pIn, 1)
              val () = Posix.IO.close c2pIn
              val _ = Posix.Process.waitpid (Posix.Process.W_CHILD pid, [])
            in
              Byte.bytesToString resVec = "B"
            end
      val () = check ("disk close(f2) preserved OS SHARED lock against child", childBlocked)

      (* Intra-process conflict checks: Reserved / Pending / Exclusive *)
      val () = check ("disk f3 LockReserved", SqliteVfs.lock (f3, SqliteVfs.LockReserved))
      val () = check ("disk f1 checkReservedLock true", SqliteVfs.checkReservedLock f1)
      val () = check ("disk f1 LockReserved blocked by f3", not (SqliteVfs.lock (f1, SqliteVfs.LockReserved)))
      val () = check ("disk f3 LockExclusive blocked by f1 Shared (enters Pending)",
        not (SqliteVfs.lock (f3, SqliteVfs.LockExclusive)))
      val f4 = SqliteVfs.openFile (v, dbPath, [SqliteVfs.ReadWrite, SqliteVfs.MainDb])
      val () = check ("disk f4 LockShared blocked by f3 Pending", not (SqliteVfs.lock (f4, SqliteVfs.LockShared)))
      val () = SqliteVfs.unlock (f1, SqliteVfs.LockNone)
      val () = check ("disk f3 LockExclusive succeeds once f1 unlocked", SqliteVfs.lock (f3, SqliteVfs.LockExclusive))
      val () = SqliteVfs.unlock (f3, SqliteVfs.LockShared)
      val () = check ("disk f4 LockShared succeeds after f3 downgraded to Shared",
        SqliteVfs.lock (f4, SqliteVfs.LockShared))
      val () = SqliteVfs.unlock (f3, SqliteVfs.LockNone)
      val () = SqliteVfs.unlock (f4, SqliteVfs.LockNone)
      val () = check ("disk checkReservedLock false", not (SqliteVfs.checkReservedLock f1))

      (* Truncate, randomBytes, sleepMicros *)
      val () = SqliteVfs.truncate (f1, Position.fromInt 16)
      val () = check ("disk truncate size 16", SqliteVfs.fileSize f1 = Position.fromInt 16)
      val rnd = SqliteVfs.randomBytes (v, 16)
      val () = check ("disk randomBytes length 16", Word8Vector.length rnd = 16)
      val () = SqliteVfs.sleepMicros (v, 100)

      val () = SqliteVfs.closeFile f1
      val () = SqliteVfs.closeFile f3
      val () = SqliteVfs.closeFile f4
      val () = SqliteVfs.deleteFile (v, dbPath, true)
      val () = check ("disk deleted", not (SqliteVfs.fileExists (v, dbPath)))
    in
      ()
    end

  fun testDiskShm () =
    let
      val v = SqliteVfs.diskVfs ()
      val base = OS.FileSys.tmpName ()
      val () = OS.FileSys.remove base handle OS.SysErr _ => ()
      val dbPath = base ^ ".db"
      val f1 = SqliteVfs.openFile (v, dbPath, [SqliteVfs.ReadWrite, SqliteVfs.Create, SqliteVfs.MainDb])
      val f2 = SqliteVfs.openFile (v, dbPath, [SqliteVfs.ReadWrite, SqliteVfs.MainDb])

      val r1_0 = SqliteVfs.shmMap (f1, 0, 32768, true)
      val r1_1 = SqliteVfs.shmMap (f1, 1, 32768, true)
      val r2_0 = SqliteVfs.shmMap (f2, 0, 32768, true)
      val () = SqliteVfs.shmStore32 (r1_0, 0, 0wxCAFEBABE)
      val () = SqliteVfs.shmWrite (r1_1, 64, Byte.stringToBytes "region1-data")
      val () = SqliteVfs.shmBarrier f1
      val () = check ("disk shm load32 across handles", SqliteVfs.shmLoad32 (r2_0, 0) = (0wxCAFEBABE : Word32.word))
      val () = check ("disk shm read region 1", Byte.bytesToString (SqliteVfs.shmRead (r1_1, 64, 12)) = "region1-data")

      (* Intra-process shmLock conflict rules on slots 0..7 *)
      val () = check ("disk shmLock f1 shared slot 0", SqliteVfs.shmLock (f1, 0, 1, SqliteVfs.ShmLockShared))
      val () = check ("disk shmLock f2 shared slot 0", SqliteVfs.shmLock (f2, 0, 1, SqliteVfs.ShmLockShared))
      val () = check ("disk shmLock f1 excl slot 0 blocked by f2 shared",
        not (SqliteVfs.shmLock (f1, 0, 1, SqliteVfs.ShmLockExclusive)))
      val () = check ("disk shmLock f2 excl slot 1", SqliteVfs.shmLock (f2, 1, 1, SqliteVfs.ShmLockExclusive))
      val () = check ("disk shmLock f1 shared slot 1 blocked by f2 excl",
        not (SqliteVfs.shmLock (f1, 1, 1, SqliteVfs.ShmLockShared)))
      val () = check ("disk shmUnlock f1 shared slot 0", SqliteVfs.shmLock (f1, 0, 1, SqliteVfs.ShmUnlockShared))
      val () = check ("disk shmLock f1 excl slot 0 still blocked by f2",
        not (SqliteVfs.shmLock (f1, 0, 1, SqliteVfs.ShmLockExclusive)))
      val () = check ("disk shmUnlock f2 shared slot 0", SqliteVfs.shmLock (f2, 0, 1, SqliteVfs.ShmUnlockShared))
      val () = check ("disk shmUnlock f2 excl slot 1", SqliteVfs.shmLock (f2, 1, 1, SqliteVfs.ShmUnlockExclusive))
      val () = check ("disk shmLock f1 excl slots 0..1", SqliteVfs.shmLock (f1, 0, 2, SqliteVfs.ShmLockExclusive))
      val () = check ("disk shmUnlock f1 excl slots 0..1", SqliteVfs.shmLock (f1, 0, 2, SqliteVfs.ShmUnlockExclusive))

      val () = SqliteVfs.shmUnmap (f1, false)
      val () = SqliteVfs.shmUnmap (f2, true)
      val () = check ("disk shm file unlinked", not (SqliteVfs.fileExists (v, dbPath ^ "-shm")))
      val () = SqliteVfs.closeFile f1
      val () = SqliteVfs.closeFile f2
      val () = SqliteVfs.deleteFile (v, dbPath, true)
    in
      ()
    end

  fun testMemVfs () =
    let
      val v = SqliteVfs.memVfs ()
      val f1 = SqliteVfs.openFile (v, "mem/test.db", [SqliteVfs.ReadWrite, SqliteVfs.Create, SqliteVfs.MainDb])
      val f2 = SqliteVfs.openFile (v, "/mem/test.db", [SqliteVfs.ReadWrite, SqliteVfs.MainDb])
      val () = check ("mem fileExists", SqliteVfs.fileExists (v, "mem/test.db"))
      val () = SqliteVfs.writeAt (f1, Position.fromInt 10, Byte.stringToBytes "abcde")
      val rd = SqliteVfs.readAt (f2, Position.fromInt 0, 20)
      val () = check ("mem shared named file + sparse zeros",
        Word8Vector.length rd = 20
        andalso Word8Vector.sub (rd, 0) = 0w0
        andalso Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (rd, 10, SOME 5))) = "abcde"
        andalso Word8Vector.sub (rd, 19) = 0w0)
      val () = SqliteVfs.truncate (f1, Position.fromInt 12)
      val () = check ("mem truncate size 12", SqliteVfs.fileSize f2 = Position.fromInt 12)

      (* Anonymous :memory: files are isolated *)
      val a1 = SqliteVfs.openFile (v, ":memory:", [SqliteVfs.ReadWrite, SqliteVfs.Create])
      val a2 = SqliteVfs.openFile (v, ":memory:", [SqliteVfs.ReadWrite, SqliteVfs.Create])
      val () = SqliteVfs.writeAt (a1, Position.fromInt 0, Byte.stringToBytes "private")
      val () = check ("mem :memory: isolated", SqliteVfs.fileSize a2 = Position.fromInt 0)

      (* Locks and SHM *)
      val () = check ("mem f1 Shared", SqliteVfs.lock (f1, SqliteVfs.LockShared))
      val () = check ("mem f2 Reserved", SqliteVfs.lock (f2, SqliteVfs.LockReserved))
      val () = check ("mem f1 checkReservedLock", SqliteVfs.checkReservedLock f1)
      val () = check ("mem f2 Exclusive blocked by f1 Shared", not (SqliteVfs.lock (f2, SqliteVfs.LockExclusive)))
      val () = SqliteVfs.unlock (f1, SqliteVfs.LockNone)
      val () = check ("mem f2 Exclusive succeeds", SqliteVfs.lock (f2, SqliteVfs.LockExclusive))
      val () = SqliteVfs.unlock (f2, SqliteVfs.LockNone)

      val r1 = SqliteVfs.shmMap (f1, 0, 32768, true)
      val r2 = SqliteVfs.shmMap (f2, 0, 32768, false)
      val () = SqliteVfs.shmStore32 (r1, 16, 0wx12345678)
      val () = SqliteVfs.shmBarrier f1
      val () = check ("mem shm load32", SqliteVfs.shmLoad32 (r2, 16) = (0wx12345678 : Word32.word))
      val () = check ("mem shmLock shared f1", SqliteVfs.shmLock (f1, 2, 2, SqliteVfs.ShmLockShared))
      val () = check ("mem shmLock excl f2 blocked", not (SqliteVfs.shmLock (f2, 3, 1, SqliteVfs.ShmLockExclusive)))
      val () = check ("mem shmUnlock shared f1", SqliteVfs.shmLock (f1, 2, 2, SqliteVfs.ShmUnlockShared))
      val () = check ("mem shmLock excl f2 ok", SqliteVfs.shmLock (f2, 3, 1, SqliteVfs.ShmLockExclusive))

      val () = SqliteVfs.shmUnmap (f1, false)
      val () = SqliteVfs.shmUnmap (f2, true)
      val () = SqliteVfs.closeFile f1
      val () = SqliteVfs.closeFile f2
      val () = SqliteVfs.closeFile a1
      val () = SqliteVfs.closeFile a2
      val () = SqliteVfs.deleteFile (v, "mem/test.db", true)
      val () = check ("mem deleted", not (SqliteVfs.fileExists (v, "mem/test.db")))
    in
      ()
    end

  fun testSimPowerCutAndTornSectors () =
    let
      val baseCfg = SqliteVfs.defaultSimConfig 0w42
      val cleanCfg =
        {seed = #seed baseCfg,
         sectorSize = 512,
         failAfterWrites = NONE,
         failAfterSyncs = NONE,
         ioErrorRatePpm = 0,
         shortReadRatePpm = 0,
         enospcLimitBytes = NONE,
         tearSectorOnCrash = false,
         reorderUnflushed = false}
      val (env, v) = SqliteVfs.simVfs cleanCfg

      (* 1. Unflushed create + write vanishes on power cut *)
      val fVol = SqliteVfs.openFile (v, "/sim/temp.db", [SqliteVfs.ReadWrite, SqliteVfs.Create])
      val () = SqliteVfs.writeAt (fVol, Position.fromInt 0, mkBytes (512, 0wx11))
      val () = SqliteVfs.simPowerCut env
      val () = check ("sim unflushed create dropped", not (SqliteVfs.fileExists (v, "/sim/temp.db")))
      val () = check ("sim snapshot empty", null (SqliteVfs.simSnapshotDisk env))
      val () = expectVfsErr ("sim old handle invalidated on power cut",
        fn SqliteVfs.IoRead => true | _ => false,
        fn () => SqliteVfs.readAt (fVol, Position.fromInt 0, 4))

      (* 2. Synced write survives; subsequent unflushed write dropped cleanly *)
      val f1 = SqliteVfs.openFile (v, "/sim/a.db", [SqliteVfs.ReadWrite, SqliteVfs.Create])
      val secAA = mkBytes (512, 0wxAA)
      val secBB = mkBytes (512, 0wxBB)
      val () = SqliteVfs.writeAt (f1, Position.fromInt 0, secAA)
      val () = SqliteVfs.sync (f1, SqliteVfs.SyncFull)
      val () = SqliteVfs.writeAt (f1, Position.fromInt 0, secBB)
      val () = SqliteVfs.simPowerCut env
      val f1r = SqliteVfs.openFile (v, "/sim/a.db", [SqliteVfs.ReadWrite])
      val () = check ("sim synced data survives, unflushed dropped",
        SqliteVfs.readAt (f1r, Position.fromInt 0, 512) = secAA)

      (* 3. Un-fsynced delete vs fsynced delete *)
      val () = SqliteVfs.closeFile f1r
      val () = SqliteVfs.deleteFile (v, "/sim/a.db", false)
      val () = check ("sim volatile fileExists false after un-fsynced delete",
        not (SqliteVfs.fileExists (v, "/sim/a.db")))
      val () = SqliteVfs.simPowerCut env
      val () = check ("sim un-fsynced delete dropped, file reappears",
        SqliteVfs.fileExists (v, "/sim/a.db"))

      (* 4. Torn 512-byte sector on crash *)
      val tearCfg =
        {seed = #seed baseCfg,
         sectorSize = 512,
         failAfterWrites = NONE,
         failAfterSyncs = NONE,
         ioErrorRatePpm = 0,
         shortReadRatePpm = 0,
         enospcLimitBytes = NONE,
         tearSectorOnCrash = true,
         reorderUnflushed = false}
      val () = SqliteVfs.simSetConfig (env, tearCfg)
      val f2 = SqliteVfs.openFile (v, "/sim/a.db", [SqliteVfs.ReadWrite])
      val () = SqliteVfs.writeAt (f2, Position.fromInt 0, secBB)
      val () = SqliteVfs.simPowerCut env
      val snap = SqliteVfs.simSnapshotDisk env
      val tornOk =
        case snap of
          [("/sim/a.db", bytes)] =>
            Word8Vector.length bytes = 512
            andalso Word8Vector.sub (bytes, 0) = 0wxBB
            andalso Word8Vector.sub (bytes, 511) = 0wxAA
        | _ => false
      val () = check ("sim torn sector mixes new prefix and old suffix", tornOk)

      (* 5. Fsynced dir delete removes durably and increments dirSyncs *)
      val () = SqliteVfs.deleteFile (v, "/sim/a.db", true)
      val () = SqliteVfs.simPowerCut env
      val () = check ("sim fsynced delete durable", not (SqliteVfs.fileExists (v, "/sim/a.db")))
      val st = SqliteVfs.simStats env
      val () = check ("sim dirSyncs and crashes tracked", #dirSyncs st = 1 andalso #crashes st = 5)
    in
      ()
    end

  fun runWorkload (seed : Word64.word) =
    let
      val (env, v) = SqliteVfs.simVfs (SqliteVfs.defaultSimConfig seed)
      val f = SqliteVfs.openFile (v, "/sim/w.db", [SqliteVfs.ReadWrite, SqliteVfs.Create])
      val () = SqliteVfs.writeAt (f, Position.fromInt 0, mkPattern (1024, 1))
      val () = SqliteVfs.sync (f, SqliteVfs.SyncFull)
      val () = SqliteVfs.writeAt (f, Position.fromInt 0, mkPattern (1024, 2))
      val () = SqliteVfs.writeAt (f, Position.fromInt 512, mkPattern (1024, 3))
      val () = SqliteVfs.writeAt (f, Position.fromInt 1024, mkPattern (512, 4))
      val rnd = SqliteVfs.randomBytes (v, 32)
      val () = SqliteVfs.sleepMicros (v, 500)
      val () = SqliteVfs.simPowerCut env
    in
      (SqliteVfs.simSnapshotDisk env, rnd, SqliteVfs.simStats env)
    end

  fun testSimDeterminismAndFaults () =
    let
      val (s1, r1, st1) = runWorkload 0wxDEADBEEFCAFEBABE
      val (s2, r2, st2) = runWorkload 0wxDEADBEEFCAFEBABE
      val () = check ("sim seed replay identical snapshot", s1 = s2)
      val () = check ("sim seed replay identical randomBytes", r1 = r2)
      val () = check ("sim seed replay identical stats", st1 = st2)

      (* Fault injection checks *)
      val cfg =
        {seed = 0w99,
         sectorSize = 512,
         failAfterWrites = SOME 2,
         failAfterSyncs = SOME 1,
         ioErrorRatePpm = 0,
         shortReadRatePpm = 0,
         enospcLimitBytes = SOME (Position.fromInt 1000),
         tearSectorOnCrash = false,
         reorderUnflushed = false}
      val (env, v) = SqliteVfs.simVfs cfg
      val f = SqliteVfs.openFile (v, "/sim/fault.db", [SqliteVfs.ReadWrite, SqliteVfs.Create])
      val () = SqliteVfs.writeAt (f, Position.fromInt 0, mkBytes (256, 0w1))
      val () = SqliteVfs.sync (f, SqliteVfs.SyncNormal)
      val () = expectVfsErr ("sim failAfterSyncs",
        fn SqliteVfs.IoFsync => true | _ => false,
        fn () => SqliteVfs.sync (f, SqliteVfs.SyncNormal))
      val () = expectVfsErr ("sim enospc",
        fn SqliteVfs.IoNoSpc => true | _ => false,
        fn () => SqliteVfs.writeAt (f, Position.fromInt 0, mkBytes (1200, 0w2)))
      val () = SqliteVfs.writeAt (f, Position.fromInt 256, mkBytes (256, 0w3))
      val () = expectVfsErr ("sim failAfterWrites",
        fn SqliteVfs.IoWrite => true | _ => false,
        fn () => SqliteVfs.writeAt (f, Position.fromInt 512, mkBytes (64, 0w4)))

      (* Short read and I/O error rate *)
      val srCfg =
        {seed = 0w99,
         sectorSize = 512,
         failAfterWrites = NONE,
         failAfterSyncs = NONE,
         ioErrorRatePpm = 0,
         shortReadRatePpm = 1000000,
         enospcLimitBytes = NONE,
         tearSectorOnCrash = false,
         reorderUnflushed = false}
      val () = SqliteVfs.simSetConfig (env, srCfg)
      val () = expectVfsErr ("sim shortReadRatePpm",
        fn SqliteVfs.IoShortRead => true | _ => false,
        fn () => SqliteVfs.readAt (f, Position.fromInt 0, 16))
      val ioCfg =
        {seed = 0w99,
         sectorSize = 512,
         failAfterWrites = NONE,
         failAfterSyncs = NONE,
         ioErrorRatePpm = 1000000,
         shortReadRatePpm = 0,
         enospcLimitBytes = NONE,
         tearSectorOnCrash = false,
         reorderUnflushed = false}
      val () = SqliteVfs.simSetConfig (env, ioCfg)
      val () = expectVfsErr ("sim ioErrorRatePpm read",
        fn SqliteVfs.IoRead => true | _ => false,
        fn () => SqliteVfs.readAt (f, Position.fromInt 0, 16))
      val st = SqliteVfs.simStats env
      val () = check ("sim injectedFaults >= 5", #injectedFaults st >= 5)
    in
      ()
    end

  fun testSimLocksAndShm () =
    let
      val (env, v) = SqliteVfs.simVfs (SqliteVfs.defaultSimConfig 0w777)
      val f1 = SqliteVfs.openFile (v, "/sim/lock.db", [SqliteVfs.ReadWrite, SqliteVfs.Create])
      val f2 = SqliteVfs.openFile (v, "/sim/lock.db", [SqliteVfs.ReadWrite])
      val () = check ("sim f1 Shared", SqliteVfs.lock (f1, SqliteVfs.LockShared))
      val () = check ("sim f2 Reserved", SqliteVfs.lock (f2, SqliteVfs.LockReserved))
      val () = check ("sim f1 checkReservedLock", SqliteVfs.checkReservedLock f1)
      val () = check ("sim f2 Exclusive blocked", not (SqliteVfs.lock (f2, SqliteVfs.LockExclusive)))
      val () = SqliteVfs.unlock (f1, SqliteVfs.LockNone)
      val () = check ("sim f2 Exclusive ok", SqliteVfs.lock (f2, SqliteVfs.LockExclusive))
      val r1 = SqliteVfs.shmMap (f1, 0, 32768, true)
      val r2 = SqliteVfs.shmMap (f2, 0, 32768, false)
      val () = SqliteVfs.shmStore32 (r1, 0, 0wxFEEDFACE)
      val () = SqliteVfs.shmBarrier f1
      val () = check ("sim shm load32", SqliteVfs.shmLoad32 (r2, 0) = (0wxFEEDFACE : Word32.word))
      val () = check ("sim shmLock f1 shared", SqliteVfs.shmLock (f1, 0, 1, SqliteVfs.ShmLockShared))
      val () = check ("sim shmLock f2 excl blocked", not (SqliteVfs.shmLock (f2, 0, 1, SqliteVfs.ShmLockExclusive)))
      val () = SqliteVfs.simPowerCut env
      val () = expectVfsErr ("sim shm invalidated on power cut",
        fn SqliteVfs.IoShmMap => true | _ => false,
        fn () => SqliteVfs.shmLoad32 (r1, 0))
    in
      ()
    end

  fun testVfsRegressions () =
    let
      (* 1. Failed LockNone -> LockExclusive must NOT leak LockPending across all 3 backends *)
      fun checkNoPendingLeak (label : string, v : SqliteVfs.vfs, path : string) =
        let
          val a = SqliteVfs.openFile (v, path, [SqliteVfs.ReadWrite, SqliteVfs.Create, SqliteVfs.MainDb])
          val b = SqliteVfs.openFile (v, path, [SqliteVfs.ReadWrite, SqliteVfs.MainDb])
          val c = SqliteVfs.openFile (v, path, [SqliteVfs.ReadWrite, SqliteVfs.MainDb])
          val () = check (label ^ " a LockShared", SqliteVfs.lock (a, SqliteVfs.LockShared))
          val () = check (label ^ " b LockNone->LockExclusive blocked",
            not (SqliteVfs.lock (b, SqliteVfs.LockExclusive)))
          val () = check (label ^ " c LockShared still succeeds (no leaked LockPending)",
            SqliteVfs.lock (c, SqliteVfs.LockShared))
          val () = SqliteVfs.closeFile c
          val () = SqliteVfs.closeFile b
          val () = SqliteVfs.closeFile a
        in
          ()
        end

      val mv = SqliteVfs.memVfs ()
      val () = checkNoPendingLeak ("mem", mv, "/mem/nopend.db")
      val (_, sv) = SqliteVfs.simVfs (SqliteVfs.defaultSimConfig 0w888)
      val () = checkNoPendingLeak ("sim", sv, "/sim/nopend.db")
      val dv = SqliteVfs.diskVfs ()
      val base = OS.FileSys.tmpName ()
      val () = OS.FileSys.remove base handle OS.SysErr _ => ()
      val dPath = base ^ "_reg.db"
      val () = checkNoPendingLeak ("disk", dv, dPath)

      (* 2. DiskVfs LockPending -> LockReserved downgrade and read-only enforcement *)
      val d1 = SqliteVfs.openFile (dv, dPath, [SqliteVfs.ReadWrite, SqliteVfs.MainDb])
      val d2 = SqliteVfs.openFile (dv, dPath, [SqliteVfs.ReadOnly, SqliteVfs.MainDb])
      val () = check ("disk d1 LockPending", SqliteVfs.lock (d1, SqliteVfs.LockPending))
      val () = check ("disk d2 LockShared blocked by Pending", not (SqliteVfs.lock (d2, SqliteVfs.LockShared)))
      val () = SqliteVfs.unlock (d1, SqliteVfs.LockReserved)
      val () = check ("disk d2 LockShared succeeds after Pending->Reserved", SqliteVfs.lock (d2, SqliteVfs.LockShared))
      val () = check ("disk checkReservedLock true after Pending->Reserved", SqliteVfs.checkReservedLock d2)
      val () = expectVfsErr ("disk readOnly writeAt raises IoAcces",
        fn SqliteVfs.IoAcces => true | _ => false,
        fn () => SqliteVfs.writeAt (d2, Position.fromInt 0, mkBytes (4, 0w1)))
      val () = expectVfsErr ("disk readOnly LockReserved raises IoAcces",
        fn SqliteVfs.IoAcces => true | _ => false,
        fn () => ignore (SqliteVfs.lock (d2, SqliteVfs.LockReserved)))
      val () = SqliteVfs.closeFile d2
      val () = SqliteVfs.closeFile d1
      val () = SqliteVfs.deleteFile (dv, dPath, true)

      (* 3. MemVfs anonymous :memory: SHM isolation and shmMap overflow/failure safety *)
      val m1 = SqliteVfs.openFile (mv, ":memory:", [SqliteVfs.ReadWrite, SqliteVfs.Create])
      val m2 = SqliteVfs.openFile (mv, ":memory:", [SqliteVfs.ReadWrite, SqliteVfs.Create])
      val sr1 = SqliteVfs.shmMap (m1, 0, 32768, true)
      val sr2 = SqliteVfs.shmMap (m2, 0, 32768, true)
      val () = SqliteVfs.shmStore32 (sr1, 0, 0wx11223344)
      val () = check ("mem :memory: shm regions isolated", SqliteVfs.shmLoad32 (sr2, 0) = (0w0 : Word32.word))
      val () = expectVfsErr ("mem shmMap overflow raises IoShmMap",
        fn SqliteVfs.IoShmMap => true | _ => false,
        fn () => SqliteVfs.shmMap (m1, Option.valOf Int.maxInt, 32768, true))
      val () = SqliteVfs.closeFile m1
      val () = SqliteVfs.closeFile m2

      (* 4. SimVfs sparse 1 GiB truncate is fast and zeroes properly *)
      val sf = SqliteVfs.openFile (sv, "/sim/sparse.db", [SqliteVfs.ReadWrite, SqliteVfs.Create])
      val () = SqliteVfs.writeAt (sf, Position.fromInt 1073741824, mkBytes (512, 0wx5A))
      val () = SqliteVfs.sync (sf, SqliteVfs.SyncFull)
      val () = SqliteVfs.truncate (sf, Position.fromInt 0)
      val () = check ("sim sparse truncate to 0", SqliteVfs.fileSize sf = Position.fromInt 0)
      val () = SqliteVfs.truncate (sf, Position.fromInt 1073742336)
      val rdZ = SqliteVfs.readAt (sf, Position.fromInt 1073741824, 512)
      val () = check ("sim sparse re-extend reads zeros not stale durable bytes",
        Word8Vector.sub (rdZ, 0) = 0w0 andalso Word8Vector.sub (rdZ, 511) = 0w0)
      val () = SqliteVfs.closeFile sf
    in
      ()
    end

  val tests =
    Test.describe "sqlite-vfs"
      [Test.it "disk-basic-and-close-hazard" testDiskBasicAndCloseHazard,
       Test.it "disk-shm" testDiskShm,
       Test.it "mem-vfs" testMemVfs,
       Test.it "sim-power-cut-and-torn-sectors" testSimPowerCutAndTornSectors,
       Test.it "sim-determinism-and-faults" testSimDeterminismAndFaults,
       Test.it "sim-locks-and-shm" testSimLocksAndShm,
       Test.it "vfs-regressions" testVfsRegressions]
end

structure SqliteVfsMain = Main (struct val name = "sqlite-vfs" val tests = SqliteVfsTest.tests end)
val () = SqliteVfsMain.main ()
