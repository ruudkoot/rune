(* file: lib/sqlite/sqlite_wal.sml *)
(* Internal Write-Ahead Log (WAL) and `-shm` WAL-index engine for SqlitePager.
   Implements exact C SQLite 3.45.1 `.db-wal` and `.db-shm` binary layouts,
   dual atomic headers separated by memory barriers, 4062/4096-entry open-addressing
   hash tables, snapshot-isolated `aReadMark[0..4]` readers, WAL crash recovery,
   and PASSIVE/FULL/RESTART/TRUNCATE checkpoints. *)
structure SqliteWal =
struct
  structure PageMap = SqliteJournal.PageMap

  datatype sync_mode =
      SyncOff
    | SyncNormal
    | SyncFull
    | SyncExtra

  datatype locking_mode =
      LockingNormal
    | LockingExclusive

  datatype checkpoint_mode =
      CheckpointPassive
    | CheckpointFull
    | CheckpointRestart
    | CheckpointTruncate

  type checkpoint_result =
    {busy : bool,
     logFrames : int,
     checkpointedFrames : int}

  type wal_ctx =
    {vfs : SqliteVfs.vfs,
     dbFile : SqliteVfs.file,
     dbPath : string,
     pageSizeRef : int ref,
     readOnly : bool,
     syncRef : sync_mode ref,
     lockModeRef : locking_mode ref,
     autoCkptRef : int ref,
     busyTimeoutRef : int ref}

  type wal_handle =
    {beginRead : unit -> bool,
     endRead : unit -> unit,
     beginWrite : unit -> unit,
     commit : (Word32.word * Word8Vector.vector) list * Word32.word * bool -> unit,
     rollback : unit -> unit,
     readPage : Word32.word -> Word8Vector.vector option,
     pageCount : unit -> Word32.word option,
     checkpoint : checkpoint_mode -> checkpoint_result,
     close : bool -> unit}

  val shmRegionSize : int = 32768
  val walIndexVersion : Word32.word = 0w3007000
  val hdr1Off : int = 0
  val hdr2Off : int = 48
  val nBackfillOff : int = 96
  val readMarkBaseOff : int = 100
  val nBackfillAttemptedOff : int = 128
  val readMarkNone : Word32.word = 0wxFFFFFFFF

  val walWriteLock : int = 0
  val walCkptLock : int = 1
  val walRecoverLock : int = 2
  fun walReadLock (i : int) : int = 3 + i

  val hashTableNSlot : int = 8192
  val hashTableNPageOne : int = 4062
  val hashTableNPage : int = 4096
  val hashMult : Word32.word = 0w383
  val hashMask : Word32.word = 0w8191
  val hashTableByteOff : int = 16384
  val region0PgnoByteOff : int = 136

  type state =
    {vfs : SqliteVfs.vfs,
     dbFile : SqliteVfs.file,
     dbPath : string,
     walPath : string,
     pageSizeRef : int ref,
     readOnly : bool,
     syncRef : sync_mode ref,
     lockModeRef : locking_mode ref,
     autoCkptRef : int ref,
     busyTimeoutRef : int ref,
     walFile : SqliteVfs.file option ref,
     regions : SqliteVfs.shm_region IntMap.map ref,
     hasDbShared : bool ref,
     readLockIdx : int option ref,
     hasWriteLock : bool ref,
     myMxFrame : Word32.word ref,
     myNBackfill : Word32.word ref,
     myNPage : Word32.word ref,
     mySalt1 : Word32.word ref,
     mySalt2 : Word32.word ref,
     lastHdr : SqliteFormat.wal_index_header option ref,
     lastBackfill : Word32.word ref,
     ckptSeq : Word32.word ref,
     closed : bool ref}

  fun walExists (vfs : SqliteVfs.vfs, dbPath : string) : bool =
    SqliteVfs.fileExists (vfs, dbPath ^ "-wal")

  fun readMarkOff (i : int) : int =
    readMarkBaseOff + 4 * i

  fun hashPgno (pgno : Word32.word) : int =
    Word32.toInt (Word32.andb (Word32.* (pgno, hashMult), hashMask))

  fun frameLocation (frameNo : int) : int * int =
    if frameNo <= hashTableNPageOne then
      (0, frameNo)
    else
      let
        val adj = frameNo - hashTableNPageOne - 1
        val r = 1 + (adj div hashTableNPage)
        val localIdx = 1 + (adj mod hashTableNPage)
      in
        (r, localIdx)
      end

  fun regionBaseFrame (rIdx : int) : int =
    if rIdx = 0 then 0
    else hashTableNPageOne + (rIdx - 1) * hashTableNPage

  fun pgnoByteOff (rIdx : int, localIdx : int) : int =
    if rIdx = 0 then region0PgnoByteOff + (localIdx - 1) * 4
    else (localIdx - 1) * 4

  fun frameFileOff (frameNo : int, ps : int) : Position.int =
    let
      val hdrSz = Position.fromInt SqliteFormat.walHeaderSize
      val stride = Position.fromInt (SqliteFormat.walFrameHeaderSize + ps)
      val idx = Position.fromInt (frameNo - 1)
    in
      Position.+ (hdrSz, Position.* (idx, stride))
    end

  fun toVfsSync (s : sync_mode) : SqliteVfs.sync_mode =
    case s of
      SyncOff => SqliteVfs.SyncNormal
    | SyncNormal => SqliteVfs.SyncNormal
    | SyncFull => SqliteVfs.SyncFull
    | SyncExtra => SqliteVfs.SyncFull

  fun ensureWalFile (st : state, createIfMissing : bool) : SqliteVfs.file option =
    case !(#walFile st) of
      SOME wf => SOME wf
    | NONE =>
        if #readOnly st then
          if SqliteVfs.fileExists (#vfs st, #walPath st) then
            let
              val wf = SqliteVfs.openFile (#vfs st, #walPath st, [SqliteVfs.ReadOnly, SqliteVfs.Wal])
            in
              #walFile st := SOME wf;
              SOME wf
            end
          else NONE
        else if createIfMissing orelse SqliteVfs.fileExists (#vfs st, #walPath st) then
          let
            val wf =
              SqliteVfs.openFile
                (#vfs st, #walPath st, [SqliteVfs.ReadWrite, SqliteVfs.Create, SqliteVfs.Wal])
          in
            #walFile st := SOME wf;
            SOME wf
          end
        else NONE

  fun ensureRegion (st : state, rIdx : int, extend : bool) : SqliteVfs.shm_region =
    case IntMap.find (!(#regions st), rIdx) of
      SOME reg => reg
    | NONE =>
        let
          val reg = SqliteVfs.shmMap (#dbFile st, rIdx, shmRegionSize, extend)
        in
          #regions st := IntMap.insert (!(#regions st), rIdx, reg);
          reg
        end

  fun zeroRegionSlice (reg : SqliteVfs.shm_region, off : int, len : int) : unit =
    if len <= 0 then ()
    else
      let
        val zeros = Word8Vector.tabulate (len, fn _ => 0w0)
      in
        SqliteVfs.shmWrite (reg, off, zeros)
      end

  fun zeroRegionTables (st : state, rIdx : int) : unit =
    let
      val reg = ensureRegion (st, rIdx, not (#readOnly st))
    in
      if rIdx = 0 then
        zeroRegionSlice (reg, region0PgnoByteOff, shmRegionSize - region0PgnoByteOff)
      else
        zeroRegionSlice (reg, 0, shmRegionSize)
    end

  fun readHashSlot (reg : SqliteVfs.shm_region, h : int) : int =
    let
      val wordOff = hashTableByteOff + (h div 2) * 4
      val w = SqliteVfs.shmLoad32 (reg, wordOff)
      val v =
        if h mod 2 = 0 then Word32.andb (w, 0wxFFFF)
        else Word32.>> (w, 0w16)
    in
      Word32.toInt v
    end

  fun writeHashSlot (reg : SqliteVfs.shm_region, h : int, localIdx : int) : unit =
    let
      val off = hashTableByteOff + h * 2
      val arr = Word8Array.array (2, 0w0)
      val () = Binary.setU16LE (arr, 0, localIdx)
    in
      SqliteVfs.shmWrite (reg, off, Word8Array.vector arr)
    end

  fun insertHashEntry (st : state, frameNo : int, pgno : Word32.word) : unit =
    let
      val (rIdx, localIdx) = frameLocation frameNo
      val reg = ensureRegion (st, rIdx, true)
      val () = if rIdx >= 1 andalso localIdx = 1 then zeroRegionTables (st, rIdx) else ()
      val () = SqliteVfs.shmStore32 (reg, pgnoByteOff (rIdx, localIdx), pgno)
      val h0 = hashPgno pgno
      fun probe (h : int, steps : int) : unit =
        if steps >= hashTableNSlot then
          raise SqliteVfs.VfsError (SqliteVfs.IoCorrupt, "WAL-index hash table full")
        else
          let
            val cur = readHashSlot (reg, h)
          in
            if cur = 0 then writeHashSlot (reg, h, localIdx)
            else probe ((h + 1) mod hashTableNSlot, steps + 1)
          end
    in
      probe (h0, 0)
    end

  fun busyBudgetUs (st : state) : int =
    Int.min (Int.max (0, !(#busyTimeoutRef st)), 2147483) * 1000

  fun findFrameInWal (st : state, pgno : Word32.word, mxFrame : Word32.word) : int option =
    if mxFrame = 0w0 then NONE
    else
      let
        val mxInt = Word32.toInt mxFrame
        val (maxR, _) = frameLocation mxInt
        val h0 = hashPgno pgno
        fun searchRegion (rIdx : int) : int option =
          if rIdx < 0 then NONE
          else
            let
              val reg = ensureRegion (st, rIdx, false)
              val baseF = regionBaseFrame rIdx
              val maxLocal = if rIdx = 0 then hashTableNPageOne else hashTableNPage
              fun probe (h : int, steps : int, bestLocal : int) : int =
                if steps >= hashTableNSlot then bestLocal
                else
                  let
                    val slotVal = readHashSlot (reg, h)
                  in
                    if slotVal = 0 then bestLocal
                    else
                      let
                        val globalF = baseF + slotVal
                        val nextBest =
                          if slotVal >= 1
                             andalso slotVal <= maxLocal
                             andalso globalF <= mxInt
                             andalso slotVal > bestLocal
                             andalso SqliteVfs.shmLoad32 (reg, pgnoByteOff (rIdx, slotVal)) = pgno
                          then slotVal
                          else bestLocal
                      in
                        probe ((h + 1) mod hashTableNSlot, steps + 1, nextBest)
                      end
                  end
              val best = probe (h0, 0, 0)
            in
              if best > 0 then SOME (baseF + best)
              else searchRegion (rIdx - 1)
            end
      in
        searchRegion maxR
      end

  fun writeDualIndexHdr (st : state, hdr : SqliteFormat.wal_index_header) : unit =
    let
      val reg0 = ensureRegion (st, 0, true)
      val bytes = SqliteFormat.encodeWalIndexHeader hdr
    in
      SqliteVfs.shmWrite (reg0, hdr1Off, bytes);
      SqliteVfs.shmBarrier (#dbFile st);
      SqliteVfs.shmWrite (reg0, hdr2Off, bytes)
    end

  datatype hdr_read =
      HdrOk of SqliteFormat.wal_index_header
    | HdrUninit
    | HdrTorn

  fun tryReadHdrOnce (st : state, reg0 : SqliteVfs.shm_region) : hdr_read =
    let
      val h1 = SqliteVfs.shmRead (reg0, hdr1Off, 48)
      val () = SqliteVfs.shmBarrier (#dbFile st)
      val h2 = SqliteVfs.shmRead (reg0, hdr2Off, 48)
    in
      if h1 <> h2 then HdrTorn
      else
        case SqliteFormat.decodeWalIndexHeader (h1, 0) of
          SOME hdr =>
            if #isInit hdr then HdrOk hdr else HdrUninit
        | NONE => HdrUninit
    end

  fun tryReadHdr (st : state, reg0 : SqliteVfs.shm_region) : SqliteFormat.wal_index_header option =
    let
      fun loop (n : int) : SqliteFormat.wal_index_header option =
        case tryReadHdrOnce (st, reg0) of
          HdrOk h => SOME h
        | HdrUninit => NONE
        | HdrTorn =>
            if n >= 200 then NONE
            else
              (if n >= 20 then SqliteVfs.sleepMicros (#vfs st, 100) else ();
               loop (n + 1))
    in
      loop 0
    end

  fun lockSlotWithBusy (st : state, slot : int, count : int, lockOp : SqliteVfs.shm_lock_op, useBusy : bool) : bool =
    let
      val budgetUs = if useBusy then busyBudgetUs st else 0
      fun attempt (elapsedUs : int, delayUs : int) : bool =
        if SqliteVfs.shmLock (#dbFile st, slot, count, lockOp) then true
        else if budgetUs <= 0 orelse elapsedUs >= budgetUs then false
        else
          let
            val stepUs = Int.min (delayUs, budgetUs - elapsedUs)
            val () = SqliteVfs.sleepMicros (#vfs st, stepUs)
            val nextDelay = Int.min (delayUs * 2, 50000)
          in
            attempt (elapsedUs + stepUs, nextDelay)
          end
    in
      attempt (0, 1000)
    end

  fun releaseReadLock (st : state) : unit =
    case !(#readLockIdx st) of
      NONE => ()
    | SOME idx =>
        (ignore (SqliteVfs.shmLock (#dbFile st, walReadLock idx, 1, SqliteVfs.ShmUnlockShared));
         #readLockIdx st := NONE)

  fun releaseWriteLock (st : state) : unit =
    if not (!(#hasWriteLock st)) then ()
    else
      (ignore (SqliteVfs.shmLock (#dbFile st, walWriteLock, 1, SqliteVfs.ShmUnlockExclusive));
       #hasWriteLock st := false)

  fun sameWalHdr (a : SqliteFormat.wal_index_header, b : SqliteFormat.wal_index_header) : bool =
    #isInit a = #isInit b
    andalso #bigEndCksum a = #bigEndCksum b
    andalso #pageSize a = #pageSize b
    andalso #mxFrame a = #mxFrame b
    andalso #nPage a = #nPage b
    andalso #frameCksum1 a = #frameCksum1 b
    andalso #frameCksum2 a = #frameCksum2 b
    andalso #salt1 a = #salt1 b
    andalso #salt2 a = #salt2 b

  fun initReadMarksZero (reg0 : SqliteVfs.shm_region) : unit =
    let
      fun setMarks i =
        if i >= 5 then ()
        else
          (SqliteVfs.shmStore32 (reg0, readMarkOff i, if i = 0 then 0w0 else readMarkNone);
           setMarks (i + 1))
    in
      SqliteVfs.shmStore32 (reg0, nBackfillOff, 0w0);
      setMarks 0;
      SqliteVfs.shmStore32 (reg0, nBackfillAttemptedOff, 0w0)
    end

  fun recoverWalIndex (st : state, reg0 : SqliteVfs.shm_region) : unit =
    if #readOnly st then
      raise SqliteVfs.VfsError (SqliteVfs.IoAcces, "cannot recover WAL index on read-only database")
    else if not (lockSlotWithBusy (st, walRecoverLock, 1, SqliteVfs.ShmLockExclusive, true)) then
      raise SqliteVfs.VfsError (SqliteVfs.IoBusy, "database is locked (WAL recovery)")
    else
      let
        fun finishRecover () =
          (case tryReadHdr (st, reg0) of
             SOME _ => ()
           | NONE =>
               let
                 val wfOpt = ensureWalFile (st, false)
                 val emptyHdr : SqliteFormat.wal_index_header =
                   {version = walIndexVersion,
                    isInit = true,
                    bigEndCksum = false,
                    pageSize = !(#pageSizeRef st),
                    mxFrame = 0w0,
                    nPage = 0w0,
                    frameCksum1 = 0w0,
                    frameCksum2 = 0w0,
                    salt1 = 0w0,
                    salt2 = 0w0,
                    cksum1 = 0w0,
                    cksum2 = 0w0}
               in
                 zeroRegionTables (st, 0);
                 initReadMarksZero reg0;
                 case wfOpt of
                   NONE => writeDualIndexHdr (st, emptyHdr)
                 | SOME wf =>
                     let
                       val fsz = SqliteVfs.fileSize wf
                     in
                       if Position.< (fsz, Position.fromInt SqliteFormat.walHeaderSize) then
                         writeDualIndexHdr (st, emptyHdr)
                       else
                         let
                           val whBuf = SqliteVfs.readAt (wf, Position.fromInt 0, SqliteFormat.walHeaderSize)
                         in
                           case SqliteFormat.decodeWalHeader whBuf of
                             NONE => writeDualIndexHdr (st, emptyHdr)
                           | SOME whdr =>
                               let
                                 val ps = Word32.toInt (#pageSize whdr)
                               in
                                 if #formatVersion whdr <> walIndexVersion
                                    orelse not (SqliteJournal.isValidPageSize ps)
                                 then
                                   writeDualIndexHdr (st, emptyHdr)
                                 else
                                   let
                                     val () = #pageSizeRef st := ps
                                     val () = #ckptSeq st := #checkpointSeq whdr
                                     val bigEnd = (#magic whdr = SqliteFormat.walMagicBe)
                                     val stride = SqliteFormat.walFrameHeaderSize + ps
                                     val stridePos = Position.fromInt stride
                                     val s1 = #salt1 whdr
                                     val s2 = #salt2 whdr
                                     val hdrCk = (#checksum1 whdr, #checksum2 whdr)
                                     fun scanFrames
                                           (fNo : int,
                                            off : Position.int,
                                            curCk : Word32.word * Word32.word,
                                            pending : (int * Word32.word) list,
                                            mxF : Word32.word,
                                            nPg : Word32.word,
                                            mxCk : Word32.word * Word32.word) =
                                       if Position.> (Position.+ (off, stridePos), fsz) then
                                         (mxF, nPg, mxCk)
                                       else
                                         let
                                           val fBuf = SqliteVfs.readAt (wf, off, stride)
                                           val fh = SqliteFormat.decodeWalFrameHeader (fBuf, 0)
                                         in
                                           if #pageNo fh = 0w0 orelse #salt1 fh <> s1 orelse #salt2 fh <> s2 then
                                             (mxF, nPg, mxCk)
                                           else
                                             let
                                               val c1 = SqliteFormat.walChecksum (bigEnd, fBuf, 0, 8, curCk)
                                               val (nc1, nc2) = SqliteFormat.walChecksum (bigEnd, fBuf, 24, ps, c1)
                                             in
                                               if nc1 <> #checksum1 fh orelse nc2 <> #checksum2 fh then
                                                 (mxF, nPg, mxCk)
                                               else
                                                 let
                                                   val nextPending = (fNo, #pageNo fh) :: pending
                                                   val nextOff = Position.+ (off, stridePos)
                                                 in
                                                   if Word32.> (#dbSizeAfterCommit fh, 0w0) then
                                                     (List.app (fn (fn', pg') => insertHashEntry (st, fn', pg'))
                                                        (List.rev nextPending);
                                                      scanFrames
                                                        (fNo + 1, nextOff, (nc1, nc2), [],
                                                         Word32.fromInt fNo, #dbSizeAfterCommit fh, (nc1, nc2)))
                                                   else
                                                     scanFrames
                                                       (fNo + 1, nextOff, (nc1, nc2), nextPending,
                                                        mxF, nPg, mxCk)
                                                 end
                                             end
                                         end
                                     val (mxF, nPg, mxCk) =
                                       scanFrames
                                         (1, Position.fromInt SqliteFormat.walHeaderSize,
                                          hdrCk, [], 0w0, 0w0, hdrCk)
                                     val idxHdr : SqliteFormat.wal_index_header =
                                       {version = walIndexVersion,
                                        isInit = true,
                                        bigEndCksum = bigEnd,
                                        pageSize = ps,
                                        mxFrame = mxF,
                                        nPage = nPg,
                                        frameCksum1 = #1 mxCk,
                                        frameCksum2 = #2 mxCk,
                                        salt1 = s1,
                                        salt2 = s2,
                                        cksum1 = 0w0,
                                        cksum2 = 0w0}
                                   in
                                     writeDualIndexHdr (st, idxHdr)
                                   end
                               end
                         end
                     end
               end)
        val () =
          finishRecover ()
          handle ex =>
            (ignore (SqliteVfs.shmLock (#dbFile st, walRecoverLock, 1, SqliteVfs.ShmUnlockExclusive));
             raise ex)
        val () = ignore (SqliteVfs.shmLock (#dbFile st, walRecoverLock, 1, SqliteVfs.ShmUnlockExclusive))
      in
        ()
      end

  fun mapNeededRegions (st : state, mxFrame : Word32.word) : unit =
    if mxFrame = 0w0 then ()
    else
      let
        val (maxR, _) = frameLocation (Word32.toInt mxFrame)
        fun loop r =
          if r > maxR then ()
          else (ignore (ensureRegion (st, r, false)); loop (r + 1))
      in
        loop 1
      end

  fun verifyHdrUnchanged (st : state, reg0 : SqliteVfs.shm_region, expected : SqliteFormat.wal_index_header) : bool =
    case tryReadHdr (st, reg0) of
      NONE => false
    | SOME cur => sameWalHdr (cur, expected)

  fun beginRead (st : state) : bool =
    let
      val reg0Opt =
        (SOME (ensureRegion (st, 0, not (#readOnly st))))
        handle SqliteVfs.VfsError (SqliteVfs.IoShmMap, _) =>
          if #readOnly st then
            case ensureWalFile (st, false) of
              NONE => NONE
            | SOME wf =>
                if Position.< (SqliteVfs.fileSize wf, Position.fromInt SqliteFormat.walHeaderSize) then NONE
                else raise SqliteVfs.VfsError (SqliteVfs.IoShmMap, "read-only WAL requires -shm")
          else raise SqliteVfs.VfsError (SqliteVfs.IoShmMap, "failed to map -shm")
    in
      case reg0Opt of
        NONE =>
          (#readLockIdx st := NONE;
           #myMxFrame st := 0w0;
           #myNBackfill st := 0w0;
           #myNPage st := 0w0;
           let
             val changed =
               case !(#lastHdr st) of
                 NONE => false
               | SOME _ => true
           in
             #lastHdr st := NONE;
             changed
           end)
      | SOME reg0 =>
          let
            val budgetUs = busyBudgetUs st
            fun tryAcquire (elapsedUs : int, delayUs : int, spins : int) : bool =
              let
                val hdr =
                  case tryReadHdr (st, reg0) of
                    SOME h => h
                  | NONE =>
                      (recoverWalIndex (st, reg0);
                       case tryReadHdr (st, reg0) of
                         SOME h => h
                       | NONE => raise SqliteVfs.VfsError (SqliteVfs.IoCorrupt, "failed to initialize WAL index"))
                val mxF = #mxFrame hdr
                val () =
                  if #pageSize hdr > 0 then #pageSizeRef st := #pageSize hdr else ()
                val () = mapNeededRegions (st, mxF)
                val nBf = SqliteVfs.shmLoad32 (reg0, nBackfillOff)
                fun finishSnapshot (slotIdx : int) : bool =
                  let
                    val changed =
                      case !(#lastHdr st) of
                        NONE => true
                      | SOME prev =>
                          not (sameWalHdr (prev, hdr)) orelse !(#lastBackfill st) <> nBf
                  in
                    #readLockIdx st := SOME slotIdx;
                    #myMxFrame st := mxF;
                    #myNBackfill st := nBf;
                    #myNPage st := #nPage hdr;
                    #mySalt1 st := #salt1 hdr;
                    #mySalt2 st := #salt2 hdr;
                    #lastHdr st := SOME hdr;
                    #lastBackfill st := nBf;
                    changed
                  end
                fun tryExistingSlot (i : int) : int option =
                  if i >= 5 then NONE
                  else
                    let
                      val rm = SqliteVfs.shmLoad32 (reg0, readMarkOff i)
                    in
                      if rm = mxF then
                        if SqliteVfs.shmLock (#dbFile st, walReadLock i, 1, SqliteVfs.ShmLockShared) then
                          if SqliteVfs.shmLoad32 (reg0, readMarkOff i) = mxF
                             andalso verifyHdrUnchanged (st, reg0, hdr)
                          then SOME i
                          else
                            (ignore (SqliteVfs.shmLock (#dbFile st, walReadLock i, 1, SqliteVfs.ShmUnlockShared));
                             tryExistingSlot (i + 1))
                        else tryExistingSlot (i + 1)
                      else tryExistingSlot (i + 1)
                    end
                fun tryClaimSlot (i : int) : int option =
                  if i >= 5 then NONE
                  else if SqliteVfs.shmLock (#dbFile st, walReadLock i, 1, SqliteVfs.ShmLockExclusive) then
                    let
                      val hdrStillOk = verifyHdrUnchanged (st, reg0, hdr)
                    in
                      if not hdrStillOk then
                        (ignore (SqliteVfs.shmLock (#dbFile st, walReadLock i, 1, SqliteVfs.ShmUnlockExclusive));
                         NONE)
                      else
                        let
                          val () =
                            (SqliteVfs.shmStore32 (reg0, readMarkOff i, mxF);
                             SqliteVfs.shmBarrier (#dbFile st))
                            handle ex =>
                              (ignore (SqliteVfs.shmLock (#dbFile st, walReadLock i, 1, SqliteVfs.ShmUnlockExclusive));
                               raise ex)
                          val () = ignore (SqliteVfs.shmLock (#dbFile st, walReadLock i, 1, SqliteVfs.ShmUnlockExclusive))
                          val gotShared = SqliteVfs.shmLock (#dbFile st, walReadLock i, 1, SqliteVfs.ShmLockShared)
                        in
                          if gotShared
                             andalso SqliteVfs.shmLoad32 (reg0, readMarkOff i) = mxF
                             andalso verifyHdrUnchanged (st, reg0, hdr)
                          then SOME i
                          else
                            (if gotShared then
                               ignore (SqliteVfs.shmLock (#dbFile st, walReadLock i, 1, SqliteVfs.ShmUnlockShared))
                             else ();
                             tryClaimSlot (i + 1))
                        end
                    end
                  else tryClaimSlot (i + 1)
              in
                if nBf = mxF then
                  if SqliteVfs.shmLock (#dbFile st, walReadLock 0, 1, SqliteVfs.ShmLockShared) then
                    if verifyHdrUnchanged (st, reg0, hdr)
                       andalso SqliteVfs.shmLoad32 (reg0, nBackfillOff) = nBf
                    then finishSnapshot 0
                    else
                      (ignore (SqliteVfs.shmLock (#dbFile st, walReadLock 0, 1, SqliteVfs.ShmUnlockShared));
                       if spins >= 200 then
                         raise SqliteVfs.VfsError (SqliteVfs.IoBusy, "database is locked (WAL header contention)")
                       else
                         (if spins >= 20 then SqliteVfs.sleepMicros (#vfs st, 100) else ();
                          tryAcquire (elapsedUs, delayUs, spins + 1)))
                  else if budgetUs <= 0 orelse elapsedUs >= budgetUs then
                    raise SqliteVfs.VfsError (SqliteVfs.IoBusy, "database is locked (WAL read slot 0)")
                  else
                    let
                      val stepUs = Int.min (delayUs, budgetUs - elapsedUs)
                      val () = SqliteVfs.sleepMicros (#vfs st, stepUs)
                    in
                      tryAcquire (elapsedUs + stepUs, Int.min (delayUs * 2, 50000), spins)
                    end
                else
                  case tryExistingSlot 1 of
                    SOME idx => finishSnapshot idx
                  | NONE =>
                      (case tryClaimSlot 1 of
                         SOME idx => finishSnapshot idx
                       | NONE =>
                           if budgetUs <= 0 orelse elapsedUs >= budgetUs then
                             raise SqliteVfs.VfsError (SqliteVfs.IoBusy, "database is locked (WAL read marks)")
                           else
                             let
                               val stepUs = Int.min (delayUs, budgetUs - elapsedUs)
                               val () = SqliteVfs.sleepMicros (#vfs st, stepUs)
                             in
                               tryAcquire (elapsedUs + stepUs, Int.min (delayUs * 2, 50000), spins)
                             end)
              end
          in
            releaseReadLock st;
            tryAcquire (0, 1000, 0)
          end
    end

  fun endRead (st : state) : unit =
    releaseReadLock st

  fun beginWrite (st : state) : unit =
    if #readOnly st then
      raise SqliteVfs.VfsError (SqliteVfs.IoAcces, "cannot write on read-only WAL")
    else if !(#hasWriteLock st) then ()
    else
      let
        val reg0 = ensureRegion (st, 0, true)
        val () =
          if lockSlotWithBusy (st, walWriteLock, 1, SqliteVfs.ShmLockExclusive, true) then
            #hasWriteLock st := true
          else
            raise SqliteVfs.VfsError (SqliteVfs.IoBusy, "database is locked (WAL write lock)")
      in
        case tryReadHdr (st, reg0) of
          NONE =>
            (releaseWriteLock st;
             raise SqliteVfs.VfsError (SqliteVfs.IoBusy, "WAL index uninitialized during beginWrite"))
        | SOME hdr =>
            if #mxFrame hdr <> !(#myMxFrame st)
               orelse (#mxFrame hdr > 0w0 andalso (#salt1 hdr <> !(#mySalt1 st) orelse #salt2 hdr <> !(#mySalt2 st)))
            then
              (releaseWriteLock st;
               raise SqliteVfs.VfsError (SqliteVfs.IoBusy, "database snapshot is stale"))
            else ()
      end

  fun rollback (st : state) : unit =
    (releaseWriteLock st;
     releaseReadLock st)

  fun backfillFrames
        (st : state,
         reg0 : SqliteVfs.shm_region,
         wf : SqliteVfs.file,
         hdr : SqliteFormat.wal_index_header,
         nBackfill : Word32.word,
         mxSafe : Word32.word) : unit =
    if Word32.>= (nBackfill, mxSafe) then ()
    else
      let
        val ps = if #pageSize hdr > 0 then #pageSize hdr else !(#pageSizeRef st)
        val startF = Word32.toInt nBackfill + 1
        val endF = Word32.toInt mxSafe
        val () =
          if !(#syncRef st) <> SyncOff then
            SqliteVfs.sync (wf, toVfsSync (!(#syncRef st)))
          else ()
        val () = SqliteVfs.shmStore32 (reg0, nBackfillAttemptedOff, mxSafe)
        fun collect (f : int, acc : int PageMap.map) : int PageMap.map =
          if f > endF then acc
          else
            let
              val (rIdx, localIdx) = frameLocation f
              val reg = ensureRegion (st, rIdx, false)
              val pgno = SqliteVfs.shmLoad32 (reg, pgnoByteOff (rIdx, localIdx))
            in
              collect (f + 1, PageMap.insert (acc, pgno, f))
            end
        val pageMap = collect (startF, PageMap.empty)
        val lockPg = SqliteJournal.lockBytePage ps
        val truncFull = mxSafe = #mxFrame hdr andalso Word32.> (#nPage hdr, 0w0)
        val () =
          PageMap.appi (fn (pgno, f) =>
            if pgno <> 0w0 andalso pgno <> lockPg
               andalso (not truncFull orelse Word32.<= (pgno, #nPage hdr))
            then
              let
                val wOff = Position.+ (frameFileOff (f, ps), Position.fromInt SqliteFormat.walFrameHeaderSize)
                val pageBytes = SqliteVfs.readAt (wf, wOff, ps)
              in
                SqliteVfs.writeAt (#dbFile st, SqliteJournal.pageOffset (pgno, ps), pageBytes)
              end
            else ()) pageMap
        val () =
          if truncFull then
            let
              val targetSz = SqliteJournal.dbByteSize (#nPage hdr, ps)
              val curSz = SqliteVfs.fileSize (#dbFile st)
            in
              if Position.> (curSz, targetSz) then SqliteVfs.truncate (#dbFile st, targetSz) else ()
            end
          else ()
        val () =
          if !(#syncRef st) <> SyncOff then
            SqliteVfs.sync (#dbFile st, toVfsSync (!(#syncRef st)))
          else ()
        val () = SqliteVfs.shmStore32 (reg0, nBackfillOff, mxSafe)
        val () = SqliteVfs.shmBarrier (#dbFile st)
      in
        ()
      end

  fun checkpoint (st : state, mode : checkpoint_mode) : checkpoint_result =
    let
      val reg0 = ensureRegion (st, 0, not (#readOnly st))
      val useBusy = (mode <> CheckpointPassive)
      val needWriteLock = (mode <> CheckpointPassive) andalso not (#readOnly st)
    in
      if not (lockSlotWithBusy (st, walCkptLock, 1, SqliteVfs.ShmLockExclusive, useBusy)) then
        {busy = true, logFrames = 0, checkpointedFrames = 0}
      else
        let
          val gotWriteLock =
            if needWriteLock then
              lockSlotWithBusy (st, walWriteLock, 1, SqliteVfs.ShmLockExclusive, true)
            else true
          fun releaseCkptLocks () =
            (if needWriteLock andalso gotWriteLock then
               ignore (SqliteVfs.shmLock (#dbFile st, walWriteLock, 1, SqliteVfs.ShmUnlockExclusive))
             else ();
             ignore (SqliteVfs.shmLock (#dbFile st, walCkptLock, 1, SqliteVfs.ShmUnlockExclusive)))
        in
          if not gotWriteLock then
            (ignore (SqliteVfs.shmLock (#dbFile st, walCkptLock, 1, SqliteVfs.ShmUnlockExclusive));
             {busy = true, logFrames = 0, checkpointedFrames = 0})
          else
        let
          fun doCkpt () : checkpoint_result =
            let
              val hdr =
                case tryReadHdr (st, reg0) of
                  SOME h => h
                | NONE =>
                    if #readOnly st then
                      raise SqliteVfs.VfsError (SqliteVfs.IoAcces, "cannot checkpoint uninitialized WAL read-only")
                    else
                      (recoverWalIndex (st, reg0);
                       case tryReadHdr (st, reg0) of
                         SOME h => h
                       | NONE => raise SqliteVfs.VfsError (SqliteVfs.IoCorrupt, "failed WAL recovery during checkpoint"))
              val mxF = #mxFrame hdr
              val nBf0 = SqliteVfs.shmLoad32 (reg0, nBackfillOff)
            in
              if mxF = 0w0 then
                if mode = CheckpointTruncate andalso not (#readOnly st) then
                  (case ensureWalFile (st, false) of
                     NONE => {busy = false, logFrames = 0, checkpointedFrames = 0}
                   | SOME wf =>
                       if Position.> (SqliteVfs.fileSize wf, Position.fromInt 0) then
                         let
                           val gotAllReads =
                             lockSlotWithBusy (st, walReadLock 0, 5, SqliteVfs.ShmLockExclusive, true)
                         in
                           if gotAllReads then
                             ((SqliteVfs.truncate (wf, Position.fromInt 0);
                               if !(#syncRef st) <> SyncOff then
                                 SqliteVfs.sync (wf, toVfsSync (!(#syncRef st)))
                               else ())
                              handle ex =>
                                (ignore (SqliteVfs.shmLock (#dbFile st, walReadLock 0, 5, SqliteVfs.ShmUnlockExclusive));
                                 raise ex);
                              ignore (SqliteVfs.shmLock (#dbFile st, walReadLock 0, 5, SqliteVfs.ShmUnlockExclusive));
                              {busy = false, logFrames = 0, checkpointedFrames = 0})
                           else
                             {busy = true, logFrames = 0, checkpointedFrames = 0}
                         end
                       else {busy = false, logFrames = 0, checkpointedFrames = 0})
                else
                  {busy = false, logFrames = 0, checkpointedFrames = 0}
              else if #readOnly st then
                raise SqliteVfs.VfsError (SqliteVfs.IoAcces, "cannot checkpoint read-only database")
              else
                let
                  val () = mapNeededRegions (st, mxF)
                  val wf = Option.valOf (ensureWalFile (st, true))
                  fun scanReadMarks (i : int, mxSafe : Word32.word, held : int list, hitBusy : bool) =
                    if i >= 5 then (mxSafe, held, hitBusy)
                    else
                      let
                        val y = SqliteVfs.shmLoad32 (reg0, readMarkOff i)
                      in
                        if Word32.< (y, mxSafe) then
                          if lockSlotWithBusy (st, walReadLock i, 1, SqliteVfs.ShmLockExclusive, useBusy) then
                            let
                              val () =
                                if i >= 1 then
                                  SqliteVfs.shmStore32 (reg0, readMarkOff i, readMarkNone)
                                else ()
                            in
                              scanReadMarks (i + 1, mxSafe, i :: held, hitBusy)
                            end
                          else
                            scanReadMarks (i + 1, y, held, true)
                        else
                          scanReadMarks (i + 1, mxSafe, held, hitBusy)
                      end
                  val (mxSafe, heldLocks, _) =
                    if Word32.< (nBf0, mxF) then scanReadMarks (0, mxF, [], false)
                    else (mxF, [], false)
                  val () =
                    (if Word32.> (mxSafe, nBf0) then
                       backfillFrames (st, reg0, wf, hdr, nBf0, mxSafe)
                     else ())
                    handle ex =>
                      (List.app (fn idx =>
                         ignore (SqliteVfs.shmLock (#dbFile st, walReadLock idx, 1, SqliteVfs.ShmUnlockExclusive))) heldLocks;
                       raise ex)
                  val () =
                    List.app (fn idx =>
                      ignore (SqliteVfs.shmLock (#dbFile st, walReadLock idx, 1, SqliteVfs.ShmUnlockExclusive))) heldLocks
                  val nBfNow = SqliteVfs.shmLoad32 (reg0, nBackfillOff)
                in
                  case mode of
                    CheckpointPassive =>
                      {busy = false,
                       logFrames = Word32.toInt mxF,
                       checkpointedFrames = Word32.toInt nBfNow}
                  | CheckpointFull =>
                      {busy = Word32.< (nBfNow, mxF),
                       logFrames = Word32.toInt mxF,
                       checkpointedFrames = Word32.toInt nBfNow}
                  | CheckpointRestart =>
                      if Word32.< (nBfNow, mxF) then
                        {busy = true,
                         logFrames = Word32.toInt mxF,
                         checkpointedFrames = Word32.toInt nBfNow}
                      else
                        let
                          val gotReads =
                            lockSlotWithBusy (st, walReadLock 0, 5, SqliteVfs.ShmLockExclusive, true)
                          val () =
                            if gotReads then
                              (SqliteVfs.shmStore32 (reg0, nBackfillOff, mxF);
                               ignore (SqliteVfs.shmLock (#dbFile st, walReadLock 0, 5, SqliteVfs.ShmUnlockExclusive)))
                            else ()
                        in
                          {busy = not gotReads,
                           logFrames = Word32.toInt mxF,
                           checkpointedFrames = Word32.toInt nBfNow}
                        end
                  | CheckpointTruncate =>
                      if Word32.< (nBfNow, mxF) then
                        {busy = true,
                         logFrames = Word32.toInt mxF,
                         checkpointedFrames = Word32.toInt nBfNow}
                      else
                        let
                          val gotReads =
                            lockSlotWithBusy (st, walReadLock 0, 5, SqliteVfs.ShmLockExclusive, true)
                        in
                          if not gotReads then
                            {busy = true,
                             logFrames = Word32.toInt mxF,
                             checkpointedFrames = Word32.toInt nBfNow}
                          else
                            let
                              fun doTrunc () =
                                let
                                  val () = SqliteVfs.truncate (wf, Position.fromInt 0)
                                  val () =
                                    if !(#syncRef st) <> SyncOff then
                                      SqliteVfs.sync (wf, toVfsSync (!(#syncRef st)))
                                    else ()
                                  val () = zeroRegionTables (st, 0)
                                  val () = initReadMarksZero reg0
                                  val resetHdr : SqliteFormat.wal_index_header =
                                    {version = walIndexVersion,
                                     isInit = true,
                                     bigEndCksum = #bigEndCksum hdr,
                                     pageSize = !(#pageSizeRef st),
                                     mxFrame = 0w0,
                                     nPage = 0w0,
                                     frameCksum1 = 0w0,
                                     frameCksum2 = 0w0,
                                     salt1 = 0w0,
                                     salt2 = 0w0,
                                     cksum1 = 0w0,
                                     cksum2 = 0w0}
                                  val () = writeDualIndexHdr (st, resetHdr)
                                  val () = #lastHdr st := SOME resetHdr
                                  val () = #lastBackfill st := 0w0
                                in
                                  ()
                                end
                              val () =
                                doTrunc ()
                                handle ex =>
                                  (ignore (SqliteVfs.shmLock (#dbFile st, walReadLock 0, 5, SqliteVfs.ShmUnlockExclusive));
                                   raise ex)
                              val () = ignore (SqliteVfs.shmLock (#dbFile st, walReadLock 0, 5, SqliteVfs.ShmUnlockExclusive))
                            in
                              {busy = false, logFrames = 0, checkpointedFrames = 0}
                            end
                        end
                end
            end
          val res =
            doCkpt ()
            handle ex => (releaseCkptLocks (); raise ex)
          val () = releaseCkptLocks ()
        in
          res
        end
        end
    end

  fun commit
        (st : state,
         pagePairs : (Word32.word * Word8Vector.vector) list,
         dbSizePages : Word32.word,
         txModified : bool) : unit =
    if not (!(#hasWriteLock st)) then
      raise SqliteVfs.VfsError (SqliteVfs.IoOther "wal", "commit without WAL write lock")
    else if not txModified orelse null pagePairs then
      (if txModified andalso dbSizePages = 0w0 then
         SqliteVfs.truncate (#dbFile st, Position.fromInt 0)
       else ();
       releaseWriteLock st;
       releaseReadLock st)
    else
      let
        val reg0 = ensureRegion (st, 0, true)
        val hdr =
          case tryReadHdr (st, reg0) of
            SOME h => h
          | NONE => raise SqliteVfs.VfsError (SqliteVfs.IoCorrupt, "WAL index missing at commit")
        val wf = Option.valOf (ensureWalFile (st, true))
        val ps = !(#pageSizeRef st)
        val curMx = #mxFrame hdr
        val curBf = SqliteVfs.shmLoad32 (reg0, nBackfillOff)
        val canTryReset =
          curMx = 0w0
          orelse (curBf = curMx
                  andalso SqliteVfs.shmLock (#dbFile st, walReadLock 1, 4, SqliteVfs.ShmLockExclusive))
        val heldResetLocks = (curMx > 0w0 andalso canTryReset)
        fun cleanupOnErr () =
          (if heldResetLocks then
             ignore (SqliteVfs.shmLock (#dbFile st, walReadLock 1, 4, SqliteVfs.ShmUnlockExclusive))
           else ();
           releaseWriteLock st;
           releaseReadLock st)
        fun writeAll () : Word32.word =
          let
            val (startFrame, bigEnd, s1, s2, initCk) =
              if canTryReset then
                let
                  val rnd = SqliteVfs.randomBytes (#vfs st, 8)
                  val r1 = Binary.getU32BE (rnd, 0)
                  val r2 = Binary.getU32BE (rnd, 4)
                  val ns1 =
                    if #salt1 hdr <> 0w0 then Word32.+ (#salt1 hdr, 0w1)
                    else if r1 = 0w0 then 0w1 else r1
                  val ns2 =
                    if ns1 = #salt1 hdr andalso r2 = #salt2 hdr then Word32.+ (r2, 0w1)
                    else r2
                  val diskCkpt =
                    if Position.>= (SqliteVfs.fileSize wf, Position.fromInt SqliteFormat.walHeaderSize) then
                      case SqliteFormat.decodeWalHeader
                             (SqliteVfs.readAt (wf, Position.fromInt 0, SqliteFormat.walHeaderSize)) of
                        SOME oldWh => #checkpointSeq oldWh
                      | NONE => 0w0
                    else 0w0
                  val baseCkpt =
                    if Word32.> (diskCkpt, !(#ckptSeq st)) then diskCkpt else !(#ckptSeq st)
                  val nextCkpt = Word32.+ (baseCkpt, 0w1)
                  val () = #ckptSeq st := nextCkpt
                  val wh : SqliteFormat.wal_header =
                    {magic = SqliteFormat.walMagicLe,
                     formatVersion = walIndexVersion,
                     pageSize = Word32.fromInt ps,
                     checkpointSeq = nextCkpt,
                     salt1 = ns1,
                     salt2 = ns2,
                     checksum1 = 0w0,
                     checksum2 = 0w0}
                  val whBytes = SqliteFormat.encodeWalHeader wh
                  val preResetHdr : SqliteFormat.wal_index_header =
                    {version = walIndexVersion,
                     isInit = true,
                     bigEndCksum = false,
                     pageSize = ps,
                     mxFrame = 0w0,
                     nPage = #nPage hdr,
                     frameCksum1 = 0w0,
                     frameCksum2 = 0w0,
                     salt1 = ns1,
                     salt2 = ns2,
                     cksum1 = 0w0,
                     cksum2 = 0w0}
                  val () = zeroRegionTables (st, 0)
                  val () = initReadMarksZero reg0
                  val () = writeDualIndexHdr (st, preResetHdr)
                  val () = SqliteVfs.writeAt (wf, Position.fromInt 0, whBytes)
                  val c1 = Binary.getU32BE (whBytes, 24)
                  val c2 = Binary.getU32BE (whBytes, 28)
                in
                  (1, false, ns1, ns2, (c1, c2))
                end
              else
                (Word32.toInt curMx + 1,
                 #bigEndCksum hdr,
                 #salt1 hdr,
                 #salt2 hdr,
                 (#frameCksum1 hdr, #frameCksum2 hdr))
            val totalPairs = List.length pagePairs
            fun writeFrames (idx : int, fNo : int, curCk : Word32.word * Word32.word,
                             pairs : (Word32.word * Word8Vector.vector) list,
                             written : (int * Word32.word) list) =
              case pairs of
                [] => (fNo - 1, curCk, List.rev written)
              | (pgno, pageBytes) :: rest =>
                  let
                    val isLast = (idx = totalPairs - 1)
                    val dbAfter = if isLast then dbSizePages else 0w0
                    val prefixArr = Word8Array.array (8, 0w0)
                    val () = Binary.setU32BE (prefixArr, 0, pgno)
                    val () = Binary.setU32BE (prefixArr, 4, dbAfter)
                    val prefixVec = Word8Array.vector prefixArr
                    val c1 = SqliteFormat.walChecksum (bigEnd, prefixVec, 0, 8, curCk)
                    val (ns0, ns1) = SqliteFormat.walChecksum (bigEnd, pageBytes, 0, ps, c1)
                    val fhBytes =
                      SqliteFormat.encodeWalFrameHeader
                        {pageNo = pgno,
                         dbSizeAfterCommit = dbAfter,
                         salt1 = s1,
                         salt2 = s2,
                         checksum1 = ns0,
                         checksum2 = ns1}
                    val fullFrame = Word8Vector.concat [fhBytes, pageBytes]
                    val () = SqliteVfs.writeAt (wf, frameFileOff (fNo, ps), fullFrame)
                  in
                    writeFrames (idx + 1, fNo + 1, (ns0, ns1), rest, (fNo, pgno) :: written)
                  end
            val (lastFrame, finalCk, writtenList) =
              writeFrames (0, startFrame, initCk, pagePairs, [])
            val () =
              if !(#syncRef st) = SyncFull orelse !(#syncRef st) = SyncExtra then
                SqliteVfs.sync (wf, SqliteVfs.SyncFull)
              else ()
            val () = List.app (fn (fNo, pgno) => insertHashEntry (st, fNo, pgno)) writtenList
            val lastFrameW = Word32.fromInt lastFrame
            val newIdxHdr : SqliteFormat.wal_index_header =
              {version = walIndexVersion,
               isInit = true,
               bigEndCksum = bigEnd,
               pageSize = ps,
               mxFrame = lastFrameW,
               nPage = dbSizePages,
               frameCksum1 = #1 finalCk,
               frameCksum2 = #2 finalCk,
               salt1 = s1,
               salt2 = s2,
               cksum1 = 0w0,
               cksum2 = 0w0}
            val () = writeDualIndexHdr (st, newIdxHdr)
            val () = #lastHdr st := SOME newIdxHdr
            val () = #lastBackfill st := SqliteVfs.shmLoad32 (reg0, nBackfillOff)
          in
            lastFrameW
          end
        val lastFrameW = writeAll () handle ex => (cleanupOnErr (); raise ex)
        val () =
          if heldResetLocks then
            ignore (SqliteVfs.shmLock (#dbFile st, walReadLock 1, 4, SqliteVfs.ShmUnlockExclusive))
          else ()
        val () = releaseWriteLock st
        val () = releaseReadLock st
        val autoLimit = !(#autoCkptRef st)
      in
        if autoLimit > 0 andalso Word32.toInt lastFrameW >= autoLimit then
          (ignore (checkpoint (st, CheckpointPassive)) handle SqliteVfs.VfsError _ => ())
        else ()
      end

  fun readPage (st : state, pgno : Word32.word) : Word8Vector.vector option =
    case !(#readLockIdx st) of
      NONE => NONE
    | SOME 0 => NONE
    | SOME _ =>
        let
          val mxF = !(#myMxFrame st)
        in
          if mxF = 0w0 then NONE
          else
            case findFrameInWal (st, pgno, mxF) of
              NONE => NONE
            | SOME fNo =>
                (case ensureWalFile (st, false) of
                   NONE => NONE
                 | SOME wf =>
                     let
                       val ps = !(#pageSizeRef st)
                       val off = Position.+ (frameFileOff (fNo, ps), Position.fromInt SqliteFormat.walFrameHeaderSize)
                     in
                       SOME (SqliteVfs.readAt (wf, off, ps))
                     end)
        end

  fun pageCount (st : state) : Word32.word option =
    if !(#myMxFrame st) > 0w0 andalso Word32.> (!(#myNPage st), 0w0) then
      SOME (!(#myNPage st))
    else NONE

  fun close (st : state, requireExclusive : bool) : unit =
    if !(#closed st) then ()
    else
      let
        val () = releaseWriteLock st
        val () = releaseReadLock st
        val isLast =
          if #readOnly st then false
          else
            let
              val got =
                if SqliteVfs.lock (#dbFile st, SqliteVfs.LockExclusive) then true
                else
                  (if !(#hasDbShared st) then
                     (SqliteVfs.unlock (#dbFile st, SqliteVfs.LockShared)
                      handle SqliteVfs.VfsError _ => ())
                   else
                     (SqliteVfs.unlock (#dbFile st, SqliteVfs.LockNone)
                      handle SqliteVfs.VfsError _ => ());
                   false)
            in
              got
            end
        val () =
          if requireExclusive andalso not isLast then
            raise SqliteVfs.VfsError (SqliteVfs.IoBusy, "cannot close WAL exclusively while other connections exist")
          else ()
        val backfillOk =
          if isLast andalso not (#readOnly st) then
            (let
               val reg0Opt = IntMap.find (!(#regions st), 0)
             in
               case reg0Opt of
                 NONE => not (walExists (#vfs st, #dbPath st))
               | SOME reg0 =>
                   let
                     val hdrOpt =
                       case tryReadHdr (st, reg0) of
                         SOME h => SOME h
                       | NONE =>
                           (case ensureWalFile (st, false) of
                              NONE => NONE
                            | SOME wf =>
                                if Position.>= (SqliteVfs.fileSize wf, Position.fromInt SqliteFormat.walHeaderSize) then
                                  (recoverWalIndex (st, reg0); tryReadHdr (st, reg0))
                                else NONE)
                   in
                     case hdrOpt of
                       NONE =>
                         (case ensureWalFile (st, false) of
                            NONE => true
                          | SOME wf =>
                              Position.< (SqliteVfs.fileSize wf, Position.fromInt SqliteFormat.walHeaderSize))
                     | SOME hdr =>
                         let
                           val mxF = #mxFrame hdr
                           val nBf = SqliteVfs.shmLoad32 (reg0, nBackfillOff)
                         in
                           if Word32.< (nBf, mxF) then
                             (case ensureWalFile (st, false) of
                                NONE => false
                              | SOME wf => (backfillFrames (st, reg0, wf, hdr, nBf, mxF); true))
                           else true
                         end
                   end
             end handle SqliteVfs.VfsError _ => false)
          else false
        val canDeleteWal = isLast andalso not (#readOnly st) andalso backfillOk
        val () =
          case !(#walFile st) of
            NONE => ()
          | SOME wf =>
              (SqliteVfs.closeFile wf handle SqliteVfs.VfsError _ => ();
               #walFile st := NONE)
        val () = #regions st := IntMap.empty
        val () =
          (SqliteVfs.shmUnmap (#dbFile st, canDeleteWal))
          handle SqliteVfs.VfsError _ => ()
        val () =
          if canDeleteWal andalso SqliteVfs.fileExists (#vfs st, #walPath st) then
            (SqliteVfs.deleteFile (#vfs st, #walPath st, !(#syncRef st) = SyncFull orelse !(#syncRef st) = SyncExtra))
            handle SqliteVfs.VfsError _ => ()
          else ()
        val () =
          (SqliteVfs.unlock (#dbFile st, SqliteVfs.LockNone))
          handle SqliteVfs.VfsError _ => ()
        val () = #hasDbShared st := false
        val () = #closed st := true
      in
        ()
      end

  fun openWal (ctx : wal_ctx) : wal_handle =
    let
      val st : state =
        {vfs = #vfs ctx,
         dbFile = #dbFile ctx,
         dbPath = #dbPath ctx,
         walPath = #dbPath ctx ^ "-wal",
         pageSizeRef = #pageSizeRef ctx,
         readOnly = #readOnly ctx,
         syncRef = #syncRef ctx,
         lockModeRef = #lockModeRef ctx,
         autoCkptRef = #autoCkptRef ctx,
         busyTimeoutRef = #busyTimeoutRef ctx,
         walFile = ref NONE,
         regions = ref IntMap.empty,
         hasDbShared = ref false,
         readLockIdx = ref NONE,
         hasWriteLock = ref false,
         myMxFrame = ref 0w0,
         myNBackfill = ref 0w0,
         myNPage = ref 0w0,
         mySalt1 = ref 0w0,
         mySalt2 = ref 0w0,
         lastHdr = ref NONE,
         lastBackfill = ref 0w0,
         ckptSeq = ref 0w0,
         closed = ref false}
      fun init () : unit =
        let
          val budgetUs = busyBudgetUs st
          fun acquireShared (elapsedUs : int, delayUs : int) : unit =
            if SqliteVfs.lock (#dbFile st, SqliteVfs.LockShared) then
              #hasDbShared st := true
            else if budgetUs <= 0 orelse elapsedUs >= budgetUs then
              raise SqliteVfs.VfsError (SqliteVfs.IoBusy, "database is locked (WAL open)")
            else
              let
                val stepUs = Int.min (delayUs, budgetUs - elapsedUs)
                val () = SqliteVfs.sleepMicros (#vfs st, stepUs)
              in
                acquireShared (elapsedUs + stepUs, Int.min (delayUs * 2, 50000))
              end
          val () = acquireShared (0, 1000)
          val () =
            if not (#readOnly st) then
              (ignore (ensureRegion (st, 0, true));
               ignore (ensureWalFile (st, true)))
            else
              (ignore (ensureWalFile (st, false));
               (ignore (ensureRegion (st, 0, false)))
               handle SqliteVfs.VfsError (SqliteVfs.IoShmMap, _) => ())
        in
          ()
        end
      val () =
        init ()
        handle ex =>
          ((case !(#walFile st) of
              SOME wf => (SqliteVfs.closeFile wf handle SqliteVfs.VfsError _ => ())
            | NONE => ());
           (SqliteVfs.shmUnmap (#dbFile st, false) handle SqliteVfs.VfsError _ => ());
           (if !(#hasDbShared st) then
              (SqliteVfs.unlock (#dbFile st, SqliteVfs.LockNone) handle SqliteVfs.VfsError _ => ())
            else ());
           raise ex)
    in
      {beginRead = fn () => beginRead st,
       endRead = fn () => endRead st,
       beginWrite = fn () => beginWrite st,
       commit = fn (pages, dbPages, modified) => commit (st, pages, dbPages, modified),
       rollback = fn () => rollback st,
       readPage = fn pgno => readPage (st, pgno),
       pageCount = fn () => pageCount st,
       checkpoint = fn mode => checkpoint (st, mode),
       close = fn reqExcl => close (st, reqExcl)}
    end
end
