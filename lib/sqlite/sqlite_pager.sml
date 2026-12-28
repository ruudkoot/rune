(* file: lib/sqlite/sqlite_pager.sml *)
(* Transactional page cache, rollback journal, Write-Ahead Log (`WAL`) hooks,
   hot-journal crash recovery, 5-state POSIX lock escalation, and nested
   savepoints.

   Implements: SQLITE_PAGER *)

(* Unexported internal module opaquely sealing `pager` while exposing WAL and
   multi-DB master-journal hooks for `SqliteWal` (M5) and `SqliteDml` (M10). *)
structure SqlitePagerInternal :>
sig
  type page_no = Word32.word

  datatype journal_mode =
      JournalDelete
    | JournalTruncate
    | JournalPersist
    | JournalMemory
    | JournalWal
    | JournalOff

  datatype synchronous =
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

  type pager_config =
    {vfs : SqliteVfs.vfs,
     path : string,
     readOnly : bool,
     create : bool,
     pageSize : int,
     cachePages : int,
     journalMode : journal_mode,
     synchronous : synchronous,
     lockingMode : locking_mode,
     walAutoCheckpoint : int,
     busyTimeoutMs : int}

  type pager

  exception PagerError of SqliteVfs.io_error_kind * string

  type wal_ctx =
    {vfs : SqliteVfs.vfs,
     dbFile : SqliteVfs.file,
     dbPath : string,
     pageSize : int,
     readOnly : bool,
     synchronous : synchronous,
     lockingMode : locking_mode,
     walAutoCheckpoint : int,
     busyTimeoutMs : int}

  type wal_handle =
    {beginRead : unit -> bool,
     endRead : unit -> unit,
     beginWrite : unit -> unit,
     commit : (page_no * Word8Vector.vector) list * Word32.word * bool -> unit,
     rollback : unit -> unit,
     readPage : page_no -> Word8Vector.vector option,
     pageCount : unit -> Word32.word option,
     checkpoint : checkpoint_mode -> checkpoint_result,
     close : bool -> unit}

  type wal_ops =
    {openWal : wal_ctx -> wal_handle,
     walExists : SqliteVfs.vfs * string -> bool}

  val registerWalOps : wal_ops -> unit

  val openPager : pager_config -> pager
  val closePager : pager -> unit
  val pageSize : pager -> int
  val pageCount : pager -> Word32.word
  val journalMode : pager -> journal_mode
  val setJournalMode : pager * journal_mode -> journal_mode
  val setSynchronous : pager * synchronous -> unit
  val setCachePages : pager * int -> unit
  val setLockingMode : pager * locking_mode -> locking_mode
  val beginRead : pager -> unit
  val beginWrite : pager -> unit
  val commit : pager -> unit
  val rollback : pager -> unit
  val endRead : pager -> unit
  val savepoint : pager -> int
  val releaseSavepoint : pager * int -> unit
  val rollbackToSavepoint : pager * int -> unit
  val getPage : pager * page_no -> Word8Vector.vector
  val writePage : pager * page_no * Word8Vector.vector -> unit
  val allocatePage : pager -> page_no
  val truncatePages : pager * Word32.word -> unit
  val checkpoint : pager * checkpoint_mode -> checkpoint_result
  val dbHeader : pager -> SqliteFormat.db_header
  val setDbHeader : pager * SqliteFormat.db_header -> unit

  val vfs : pager -> SqliteVfs.vfs
  val dbPath : pager -> string
  val samePager : pager * pager -> bool
  val isReadOnly : pager -> bool
  val inRead : pager -> bool
  val inWrite : pager -> bool
  val busyTimeoutMs : pager -> int
  val setBusyTimeoutMs : pager * int -> unit
  val invalidateCache : pager -> unit
  val prepareMasterCommit : pager * string -> unit
  val finishMasterCommit : pager -> unit
end =
struct
  type page_no = Word32.word

  datatype journal_mode =
      JournalDelete
    | JournalTruncate
    | JournalPersist
    | JournalMemory
    | JournalWal
    | JournalOff

  datatype synchronous =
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

  type pager_config =
    {vfs : SqliteVfs.vfs,
     path : string,
     readOnly : bool,
     create : bool,
     pageSize : int,
     cachePages : int,
     journalMode : journal_mode,
     synchronous : synchronous,
     lockingMode : locking_mode,
     walAutoCheckpoint : int,
     busyTimeoutMs : int}

  exception PagerError of SqliteVfs.io_error_kind * string

  type wal_ctx =
    {vfs : SqliteVfs.vfs,
     dbFile : SqliteVfs.file,
     dbPath : string,
     pageSize : int,
     readOnly : bool,
     synchronous : synchronous,
     lockingMode : locking_mode,
     walAutoCheckpoint : int,
     busyTimeoutMs : int}

  type wal_handle =
    {beginRead : unit -> bool,
     endRead : unit -> unit,
     beginWrite : unit -> unit,
     commit : (page_no * Word8Vector.vector) list * Word32.word * bool -> unit,
     rollback : unit -> unit,
     readPage : page_no -> Word8Vector.vector option,
     pageCount : unit -> Word32.word option,
     checkpoint : checkpoint_mode -> checkpoint_result,
     close : bool -> unit}

  type wal_ops =
    {openWal : wal_ctx -> wal_handle,
     walExists : SqliteVfs.vfs * string -> bool}

  val walOpsRef : wal_ops option ref = ref NONE

  fun registerWalOps (ops : wal_ops) : unit =
    walOpsRef := SOME ops

  structure PageHashKey : HASH_KEY =
  struct
    type hash_key = Word32.word
    val hash = Hash.word32
    fun same (a : Word32.word, b : Word32.word) = a = b
  end

  structure PageTable = HashTableFn (PageHashKey)
  structure PageMap = SqliteJournal.PageMap

  datatype lru_node = Node of
    {pgno : page_no,
     data : Word8Vector.vector ref,
     dirty : bool ref,
     prev : lru_node option ref,
     next : lru_node option ref}

  type savepoint_frame =
    {id : int,
     savedPageCount : Word32.word,
     preImages : Word8Vector.vector option PageMap.map ref,
     spilled : Position.int PageMap.map ref}

  type subjournal_state =
    {file : SqliteVfs.file,
     path : string,
     nextOff : Position.int ref}

  fun toWalSync (s : synchronous) : SqliteWal.sync_mode =
    case s of
      SyncOff => SqliteWal.SyncOff
    | SyncNormal => SqliteWal.SyncNormal
    | SyncFull => SqliteWal.SyncFull
    | SyncExtra => SqliteWal.SyncExtra

  fun toWalLockMode (m : locking_mode) : SqliteWal.locking_mode =
    case m of
      LockingNormal => SqliteWal.LockingNormal
    | LockingExclusive => SqliteWal.LockingExclusive

  fun toWalCkptMode (m : checkpoint_mode) : SqliteWal.checkpoint_mode =
    case m of
      CheckpointPassive => SqliteWal.CheckpointPassive
    | CheckpointFull => SqliteWal.CheckpointFull
    | CheckpointRestart => SqliteWal.CheckpointRestart
    | CheckpointTruncate => SqliteWal.CheckpointTruncate

  type pager =
    {vfs : SqliteVfs.vfs,
     path : string,
     readOnly : bool,
     pageSize : int ref,
     cachePages : int ref,
     journalMode : journal_mode ref,
     synchronous : synchronous ref,
     lockingMode : locking_mode ref,
     walAutoCheckpoint : int ref,
     busyTimeoutMs : int ref,
     walSyncRef : SqliteWal.sync_mode ref,
     walLockModeRef : SqliteWal.locking_mode ref,
     dbFile : SqliteVfs.file,
     lockLevel : SqliteVfs.lock_level ref,
     inRead : bool ref,
     inWrite : bool ref,
     leavingWal : bool ref,
     closed : bool ref,
     dbSizePages : Word32.word ref,
     origDbSizePages : Word32.word ref,
     txModified : bool ref,
     origChangeCounter : Word32.word option ref,
     lastFileVers : Word8Vector.vector option ref,
     lastKnownPages : Word32.word ref,
     cacheMap : lru_node PageTable.table,
     lruCleanHead : lru_node option ref,
     lruCleanTail : lru_node option ref,
     lruDirtyHead : lru_node option ref,
     lruDirtyTail : lru_node option ref,
     cacheCount : int ref,
     journalWriter : SqliteJournal.writer option ref,
     walHandle : wal_handle option ref,
     savepoints : savepoint_frame list ref,
     nextSavepointId : int ref,
     subjournal : subjournal_state option ref}

  fun wrapVfs (f : unit -> 'a) : 'a =
    f ()
    handle SqliteVfs.VfsError (k, m) => raise PagerError (k, m)
         | SqliteFormat.FormatError m => raise PagerError (SqliteVfs.IoCorrupt, m)

  fun toJournalModeKind (m : journal_mode) : SqliteJournal.mode_kind =
    case m of
      JournalDelete => SqliteJournal.ModeDelete
    | JournalTruncate => SqliteJournal.ModeTruncate
    | JournalPersist => SqliteJournal.ModePersist
    | JournalMemory => SqliteJournal.ModeMemory
    | JournalOff => SqliteJournal.ModeOff
    | JournalWal => SqliteJournal.ModeMemory

  fun toJournalSyncKind (s : synchronous) : SqliteJournal.sync_kind =
    case s of
      SyncOff => SqliteJournal.SyncOff
    | SyncNormal => SqliteJournal.SyncNormal
    | SyncFull => SqliteJournal.SyncFull
    | SyncExtra => SqliteJournal.SyncExtra

  val lockRank = SqliteVfs.lockRank

  fun samePage (Node a, Node b) : bool =
    #pgno a = #pgno b

  fun listEnds (p : pager, isDirty : bool)
      : lru_node option ref * lru_node option ref =
    if isDirty then (#lruDirtyHead p, #lruDirtyTail p)
    else (#lruCleanHead p, #lruCleanTail p)

  fun unlinkNode (p : pager, n as Node r : lru_node) : unit =
    let
      val (headRef, tailRef) = listEnds (p, !(#dirty r))
      val prevOpt = !(#prev r)
      val nextOpt = !(#next r)
    in
      (case prevOpt of
         NONE => headRef := nextOpt
       | SOME (Node pr) => #next pr := nextOpt);
      (case nextOpt of
         NONE => tailRef := prevOpt
       | SOME (Node nr) => #prev nr := prevOpt);
      #prev r := NONE;
      #next r := NONE
    end

  fun pushHead (p : pager, n as Node r : lru_node) : unit =
    let
      val (headRef, tailRef) = listEnds (p, !(#dirty r))
      val oldHead = !headRef
    in
      #prev r := NONE;
      #next r := oldHead;
      (case oldHead of
         NONE => tailRef := SOME n
       | SOME (Node hr) => #prev hr := SOME n);
      headRef := SOME n
    end

  fun touchNode (p : pager, n as Node r : lru_node) : unit =
    let
      val (headRef, _) = listEnds (p, !(#dirty r))
    in
      case !headRef of
        SOME h =>
          if samePage (h, n) then ()
          else (unlinkNode (p, n); pushHead (p, n))
      | NONE => pushHead (p, n)
    end

  fun markDirty (p : pager, n as Node r : lru_node) : unit =
    if !(#dirty r) then touchNode (p, n)
    else (unlinkNode (p, n); #dirty r := true; pushHead (p, n))

  fun markClean (p : pager, n as Node r : lru_node) : unit =
    if not (!(#dirty r)) then ()
    else (unlinkNode (p, n); #dirty r := false; pushHead (p, n))

  fun removeNode (p : pager, n as Node r : lru_node) : unit =
    (unlinkNode (p, n);
     ignore (PageTable.remove (#cacheMap p, #pgno r));
     #cacheCount p := !(#cacheCount p) - 1)

  fun invalidateCache (p : pager) : unit =
    (PageTable.clear (#cacheMap p);
     #lruCleanHead p := NONE;
     #lruCleanTail p := NONE;
     #lruDirtyHead p := NONE;
     #lruDirtyTail p := NONE;
     #cacheCount p := 0)

  fun busyBudgetUs (p : pager) : int =
    Int.min (Int.max (0, !(#busyTimeoutMs p)), 2147483) * 1000

  fun pagesFromFileSize (fsz : Position.int, ps : int) : Word32.word =
    let
      val pagesPos = Position.quot (fsz, Position.fromInt ps)
      val maxW32 = Position.fromLarge 4294967295
    in
      if Position.> (pagesPos, maxW32) then
        raise PagerError (SqliteVfs.IoCorrupt, "database exceeds maximum page count")
      else Word32.fromLargeInt (Position.toLarge pagesPos)
    end

  fun tryAcquireStep (p : pager, target : SqliteVfs.lock_level) : unit =
    if lockRank (!(#lockLevel p)) >= lockRank target then ()
    else
      let
        val dbFile = #dbFile p
        val v = #vfs p
        val budgetUs = busyBudgetUs p
        fun attempt (elapsedUs : int, delayUs : int) : unit =
          if wrapVfs (fn () => SqliteVfs.lock (dbFile, target)) then
            #lockLevel p := target
          else if budgetUs <= 0 orelse elapsedUs >= budgetUs then
            raise PagerError (SqliteVfs.IoBusy, "database is locked")
          else
            let
              val stepUs = Int.min (delayUs, budgetUs - elapsedUs)
              val () = wrapVfs (fn () => SqliteVfs.sleepMicros (v, stepUs))
              val nextDelay = Int.min (delayUs * 2, 50000)
            in
              attempt (elapsedUs + stepUs, nextDelay)
            end
      in
        attempt (0, 1000)
      end

  fun acquireLock (p : pager, target : SqliteVfs.lock_level) : unit =
    if lockRank (!(#lockLevel p)) >= lockRank target then ()
    else
      case target of
        SqliteVfs.LockExclusive =>
          (tryAcquireStep (p, SqliteVfs.LockPending);
           tryAcquireStep (p, SqliteVfs.LockExclusive))
      | _ => tryAcquireStep (p, target)

  fun releaseLock (p : pager, target : SqliteVfs.lock_level) : unit =
    if lockRank (!(#lockLevel p)) <= lockRank target then ()
    else
      (wrapVfs (fn () => SqliteVfs.unlock (#dbFile p, target));
       #lockLevel p := target)

  fun hasHeaderMagic (bytes : Word8Vector.vector) : bool =
    if Word8Vector.length bytes < 16 then false
    else
      let
        fun loop i =
          if i >= 16 then true
          else if Word8.toInt (Word8Vector.sub (bytes, i)) =
                  Char.ord (String.sub (SqliteFormat.headerMagic, i))
          then loop (i + 1)
          else false
      in
        loop 0
      end

  fun sliceFileVers (page1 : Word8Vector.vector) : Word8Vector.vector =
    Word8VectorSlice.vector (Word8VectorSlice.slice (page1, 24, SOME 16))

  fun ensureOpen (p : pager) : unit =
    if !(#closed p) then
      raise PagerError (SqliteVfs.IoOther "closed", "pager is closed")
    else ()

  fun evictOneClean (p : pager) : bool =
    case !(#lruCleanTail p) of
      NONE => false
    | SOME n => (removeNode (p, n); true)

  fun spillOneDirty (p : pager) : bool =
    if SqliteJournal.isMemPath (#path p) orelse !(#journalMode p) = JournalWal then
      false
    else
      case !(#lruDirtyTail p) of
        NONE => false
      | SOME (n as Node r) =>
          let
            val syncKind = toJournalSyncKind (!(#synchronous p))
            val () =
              case !(#journalWriter p) of
                NONE => ()
              | SOME jw =>
                  wrapVfs (fn () => SqliteJournal.syncJournal (jw, syncKind, false))
            val () = acquireLock (p, SqliteVfs.LockExclusive)
            val ps = !(#pageSize p)
            val off = SqliteJournal.pageOffset (#pgno r, ps)
            val () = wrapVfs (fn () => SqliteVfs.writeAt (#dbFile p, off, !(#data r)))
          in
            removeNode (p, n);
            true
          end

  fun ensureCacheRoom (p : pager) : unit =
    let
      val maxCap = Int.max (1, !(#cachePages p))
      fun loop () =
        if !(#cacheCount p) < maxCap then ()
        else if evictOneClean p then loop ()
        else if spillOneDirty p then loop ()
        else ()
    in
      loop ()
    end

  fun putCacheNode (p : pager, pgno : page_no, bytes : Word8Vector.vector, isDirty : bool) : unit =
    case PageTable.find (#cacheMap p, pgno) of
      SOME (n as Node r) =>
        (#data r := bytes;
         if isDirty then markDirty (p, n) else touchNode (p, n))
    | NONE =>
        let
          val () = ensureCacheRoom p
          val n = Node
            {pgno = pgno,
             data = ref bytes,
             dirty = ref isDirty,
             prev = ref NONE,
             next = ref NONE}
        in
          PageTable.insert (#cacheMap p, pgno, n);
          pushHead (p, n);
          #cacheCount p := !(#cacheCount p) + 1
        end

  fun readPageRaw (p : pager, pgno : page_no) : Word8Vector.vector =
    let
      val ps = !(#pageSize p)
    in
      case !(#walHandle p) of
        SOME wh =>
          (case wrapVfs (fn () => #readPage wh pgno) of
             SOME bytes => bytes
           | NONE =>
               wrapVfs (fn () =>
                 SqliteVfs.readAt (#dbFile p, SqliteJournal.pageOffset (pgno, ps), ps)))
      | NONE =>
          wrapVfs (fn () =>
            SqliteVfs.readAt (#dbFile p, SqliteJournal.pageOffset (pgno, ps), ps))
    end

  fun readPageForPreImage (p : pager, pgno : page_no) : Word8Vector.vector =
    case PageTable.find (#cacheMap p, pgno) of
      SOME (Node r) => !(#data r)
    | NONE => readPageRaw (p, pgno)

  fun validatePageNo (p : pager, pgno : page_no) : unit =
    let
      val ps = !(#pageSize p)
      val lockPg = SqliteJournal.lockBytePage ps
    in
      if pgno = 0w0 then
        raise PagerError (SqliteVfs.IoCorrupt, "page number 0 is invalid")
      else if pgno = lockPg then
        raise PagerError (SqliteVfs.IoCorrupt, "cannot access 1 GiB lock-byte page")
      else ()
    end

  fun detectWalFromSidecar (p : pager) : int option =
    (if SqliteJournal.isMemPath (#path p) then NONE
     else
       let
         val walPath = #path p ^ "-wal"
       in
         if not (SqliteVfs.fileExists (#vfs p, walPath)) then NONE
         else
           let
             val wf = SqliteVfs.openFile (#vfs p, walPath, [SqliteVfs.ReadOnly, SqliteVfs.Wal])
             val res =
               (let
                  val wsz = SqliteVfs.fileSize wf
                in
                  if Position.< (wsz, Position.fromInt SqliteFormat.walHeaderSize) then NONE
                  else
                    let
                      val hdrBytes = SqliteVfs.readAt (wf, Position.fromInt 0, SqliteFormat.walHeaderSize)
                    in
                      case SqliteFormat.decodeWalHeader hdrBytes of
                        NONE => NONE
                      | SOME whdr =>
                          let
                            val ps = Word32.toInt (#pageSize whdr)
                          in
                            if #formatVersion whdr = 0w3007000
                               andalso SqliteJournal.isValidPageSize ps
                            then
                              SOME ps
                            else NONE
                          end
                    end
                end)
               handle ex => (SqliteVfs.closeFile wf handle SqliteVfs.VfsError _ => (); raise ex)
           in
             SqliteVfs.closeFile wf handle SqliteVfs.VfsError _ => ();
             res
           end
       end)
    handle SqliteVfs.VfsError _ => NONE

  fun refreshMetaFromFile (p : pager) : unit =
    let
      val fsz = wrapVfs (fn () => SqliteVfs.fileSize (#dbFile p))
      val () =
        if Position.>= (fsz, Position.fromInt SqliteFormat.headerSize) then
          let
            val hdrBytes = wrapVfs (fn () => SqliteVfs.readAt (#dbFile p, Position.fromInt 0, SqliteFormat.headerSize))
          in
            if hasHeaderMagic hdrBytes then
              let
                val rawPs = Binary.getU16BE (hdrBytes, 16)
                val ps0 = if rawPs = 1 then SqliteFormat.maxPageSize else rawPs
                val wv = Binary.getU8 (hdrBytes, 18)
                val rv = Binary.getU8 (hdrBytes, 19)
                val encW = Binary.getU32BE (hdrBytes, 56)
              in
                if encW = 0w0 andalso (wv = 2 orelse rv = 2) andalso SqliteJournal.isValidPageSize ps0 then
                  (#pageSize p := ps0;
                   #journalMode p := JournalWal)
                else
                  let
                    val hdr = wrapVfs (fn () => SqliteFormat.decodeDbHeader hdrBytes)
                  in
                    #pageSize p := #pageSize hdr;
                    if #writeVersion hdr = 2 orelse #readVersion hdr = 2 then
                      #journalMode p := JournalWal
                    else ()
                  end
              end
            else ()
          end
        else
          case detectWalFromSidecar p of
            SOME walPs =>
              (#pageSize p := walPs;
               #journalMode p := JournalWal)
          | NONE => ()
      val ps = !(#pageSize p)
      val pages = pagesFromFileSize (fsz, ps)
    in
      #dbSizePages p := pages;
      #lastKnownPages p := pages
    end

  fun recoverHotJournalIfPresent (p : pager) : bool =
    if !(#journalMode p) = JournalWal then false
    else if not (wrapVfs (fn () => SqliteJournal.hasHotJournal (#vfs p, #dbFile p, #path p))) then
      false
    else if #readOnly p then
      raise PagerError (SqliteVfs.IoAcces, "cannot recover hot journal on read-only database")
    else
      let
        val prevLock = !(#lockLevel p)
        val () = acquireLock (p, SqliteVfs.LockExclusive)
        val syncKind = toJournalSyncKind (!(#synchronous p))
        val recOpt =
          (wrapVfs (fn () =>
             SqliteJournal.recoverHotJournal
               {vfs = #vfs p,
                dbFile = #dbFile p,
                dbPath = #path p,
                syncKind = syncKind}))
          handle ex =>
            (if !(#lockingMode p) = LockingNormal then
               (releaseLock (p, prevLock) handle PagerError _ => ())
             else ();
             raise ex)
        val () =
          if !(#lockingMode p) = LockingNormal then
            releaseLock (p, prevLock)
          else ()
      in
        case recOpt of
          NONE => false
        | SOME _ =>
            (invalidateCache p;
             refreshMetaFromFile p;
             #lastFileVers p := NONE;
             true)
      end

  fun closeSubjournal (p : pager) : unit =
    case !(#subjournal p) of
      NONE => ()
    | SOME sj =>
        (wrapVfs (fn () => SqliteVfs.closeFile (#file sj)) handle PagerError _ => ();
         if not (SqliteJournal.isMemPath (#path sj)) then
           (wrapVfs (fn () => SqliteVfs.deleteFile (#vfs p, #path sj, false))
            handle PagerError _ => ())
         else ();
         #subjournal p := NONE)

  fun ensureSubjournal (p : pager) : subjournal_state =
    case !(#subjournal p) of
      SOME sj => sj
    | NONE =>
        let
          val spPath = #path p ^ "-subjournal"
          val sf = wrapVfs (fn () =>
            SqliteVfs.openFile
              (#vfs p, spPath,
               [SqliteVfs.ReadWrite, SqliteVfs.Create, SqliteVfs.TempDb, SqliteVfs.Subjournal]))
          val sj : subjournal_state =
            {file = sf, path = spPath, nextOff = ref (Position.fromInt 0)}
        in
          #subjournal p := SOME sj;
          sj
        end

  fun openWalIfNeeded (p : pager) : wal_handle =
    case !(#walHandle p) of
      SOME wh => wh
    | NONE =>
        let
          val wh =
            case !walOpsRef of
              SOME ops =>
                wrapVfs (fn () =>
                  #openWal ops
                    {vfs = #vfs p,
                     dbFile = #dbFile p,
                     dbPath = #path p,
                     pageSize = !(#pageSize p),
                     readOnly = #readOnly p,
                     synchronous = !(#synchronous p),
                     lockingMode = !(#lockingMode p),
                     walAutoCheckpoint = !(#walAutoCheckpoint p),
                     busyTimeoutMs = !(#busyTimeoutMs p)})
            | NONE =>
                let
                  val w =
                    wrapVfs (fn () =>
                      SqliteWal.openWal
                        {vfs = #vfs p,
                         dbFile = #dbFile p,
                         dbPath = #path p,
                         pageSizeRef = #pageSize p,
                         readOnly = #readOnly p,
                         syncRef = #walSyncRef p,
                         lockModeRef = #walLockModeRef p,
                         autoCkptRef = #walAutoCheckpoint p,
                         busyTimeoutRef = #busyTimeoutMs p})
                in
                  {beginRead = #beginRead w,
                   endRead = #endRead w,
                   beginWrite = #beginWrite w,
                   commit = #commit w,
                   rollback = #rollback w,
                   readPage = #readPage w,
                   pageCount = #pageCount w,
                   checkpoint = fn m => #checkpoint w (toWalCkptMode m),
                   close = #close w}
                end
        in
          #walHandle p := SOME wh;
          wh
        end

  fun openPager (cfg : pager_config) : pager =
    let
      val () =
        if SqliteJournal.isValidPageSize (#pageSize cfg) then ()
        else raise PagerError (SqliteVfs.IoCorrupt, "invalid page size: " ^ Int.toString (#pageSize cfg))
      val isMem = SqliteJournal.isMemPath (#path cfg)
      val effVfs = if isMem then SqliteVfs.memVfs () else #vfs cfg
      val flags =
        if #readOnly cfg then [SqliteVfs.ReadOnly, SqliteVfs.MainDb]
        else if #create cfg then [SqliteVfs.ReadWrite, SqliteVfs.Create, SqliteVfs.MainDb]
        else [SqliteVfs.ReadWrite, SqliteVfs.MainDb]
      val dbFile = wrapVfs (fn () => SqliteVfs.openFile (effVfs, #path cfg, flags))
      val effMode =
        if isMem then
          case #journalMode cfg of
            JournalOff => JournalOff
          | _ => JournalMemory
        else #journalMode cfg
      val p : pager =
        {vfs = effVfs,
         path = #path cfg,
         readOnly = #readOnly cfg,
         pageSize = ref (#pageSize cfg),
         cachePages = ref (Int.max (1, #cachePages cfg)),
         journalMode = ref effMode,
         synchronous = ref (#synchronous cfg),
         lockingMode = ref (#lockingMode cfg),
         walAutoCheckpoint = ref (#walAutoCheckpoint cfg),
         busyTimeoutMs = ref (#busyTimeoutMs cfg),
         walSyncRef = ref (toWalSync (#synchronous cfg)),
         walLockModeRef = ref (toWalLockMode (#lockingMode cfg)),
         dbFile = dbFile,
         lockLevel = ref SqliteVfs.LockNone,
         inRead = ref false,
         inWrite = ref false,
         leavingWal = ref false,
         closed = ref false,
         dbSizePages = ref 0w0,
         origDbSizePages = ref 0w0,
         txModified = ref false,
         origChangeCounter = ref NONE,
         lastFileVers = ref NONE,
         lastKnownPages = ref 0w0,
         cacheMap = PageTable.new (Int.max (16, Int.min (256, #cachePages cfg))),
         lruCleanHead = ref NONE,
         lruCleanTail = ref NONE,
         lruDirtyHead = ref NONE,
         lruDirtyTail = ref NONE,
         cacheCount = ref 0,
         journalWriter = ref NONE,
         walHandle = ref NONE,
         savepoints = ref [],
         nextSavepointId = ref 1,
         subjournal = ref NONE}
      val () =
        (refreshMetaFromFile p;
         if not (#readOnly cfg) andalso !(#journalMode p) <> JournalWal then
           ignore (recoverHotJournalIfPresent p)
         else ();
         if !(#journalMode p) = JournalWal then
           ignore (openWalIfNeeded p)
         else ())
        handle ex => (wrapVfs (fn () => SqliteVfs.closeFile dbFile) handle PagerError _ => (); raise ex)
    in
      p
    end

  fun pageSize (p : pager) : int = !(#pageSize p)

  fun pageCount (p : pager) : Word32.word = !(#dbSizePages p)

  fun journalMode (p : pager) : journal_mode = !(#journalMode p)

  fun setSynchronous (p : pager, s : synchronous) : unit =
    (ensureOpen p;
     #synchronous p := s;
     #walSyncRef p := toWalSync s)

  fun setCachePages (p : pager, n : int) : unit =
    let
      val () = ensureOpen p
      val cap = Int.max (1, n)
      val () = #cachePages p := cap
      fun trim () =
        if !(#cacheCount p) <= cap then ()
        else if evictOneClean p then trim ()
        else ()
    in
      trim ()
    end

  fun setLockingMode (p : pager, m : locking_mode) : locking_mode =
    let
      val () = ensureOpen p
      val () = #lockingMode p := m
      val () = #walLockModeRef p := toWalLockMode m
      val () =
        if !(#journalMode p) <> JournalWal
           andalso m = LockingNormal
           andalso not (!(#inRead p))
           andalso not (!(#inWrite p))
        then
          releaseLock (p, SqliteVfs.LockNone)
        else ()
    in
      m
    end

  fun beginRead (p : pager) : unit =
    let
      val () = ensureOpen p
    in
      if !(#inRead p) orelse !(#inWrite p) then ()
      else if !(#journalMode p) = JournalWal then
        let
          val wh = openWalIfNeeded p
          val changed = wrapVfs (fn () => #beginRead wh ())
          val () = if changed then invalidateCache p else ()
          val () =
            case wrapVfs (fn () => #pageCount wh ()) of
              SOME n => #dbSizePages p := n
            | NONE => refreshMetaFromFile p
        in
          #inRead p := true
        end
      else
        let
          val prevLevel = !(#lockLevel p)
          val () = acquireLock (p, SqliteVfs.LockShared)
          fun finishRollbackRead () =
            let
              val recovered = recoverHotJournalIfPresent p
              val fsz = wrapVfs (fn () => SqliteVfs.fileSize (#dbFile p))
              val ps0 = !(#pageSize p)
              val pages0 = pagesFromFileSize (fsz, ps0)
              fun switchToWal (walPs : int) =
                (if prevLevel = SqliteVfs.LockNone andalso !(#lockingMode p) = LockingNormal then
                   releaseLock (p, SqliteVfs.LockNone)
                 else ();
                 #pageSize p := walPs;
                 #journalMode p := JournalWal;
                 invalidateCache p;
                 #lastFileVers p := NONE;
                 let
                   val wh = openWalIfNeeded p
                   val changed = wrapVfs (fn () => #beginRead wh ())
                   val () = if changed then invalidateCache p else ()
                   val () =
                     case wrapVfs (fn () => #pageCount wh ()) of
                       SOME n => #dbSizePages p := n
                     | NONE => refreshMetaFromFile p
                 in
                   #inRead p := true
                 end)
            in
              if Position.< (fsz, Position.fromInt SqliteFormat.headerSize) then
                case detectWalFromSidecar p of
                  SOME walPs => switchToWal walPs
                | NONE =>
                    (if prevLevel = SqliteVfs.LockNone andalso not recovered then
                       (invalidateCache p; #lastFileVers p := NONE)
                     else ();
                     let
                       val ps = !(#pageSize p)
                       val pages = pagesFromFileSize (fsz, ps)
                     in
                       #dbSizePages p := pages;
                       #lastKnownPages p := pages;
                       #inRead p := true
                     end)
              else
                let
                  val switchedWalOpt =
                    if prevLevel = SqliteVfs.LockNone andalso not recovered then
                      let
                        val hdrBytes = wrapVfs (fn () =>
                          SqliteVfs.readAt (#dbFile p, Position.fromInt 0, SqliteFormat.headerSize))
                      in
                        if hasHeaderMagic hdrBytes then
                          let
                            val rawPs = Binary.getU16BE (hdrBytes, 16)
                            val psH = if rawPs = 1 then SqliteFormat.maxPageSize else rawPs
                            val wv = Binary.getU8 (hdrBytes, 18)
                            val rv = Binary.getU8 (hdrBytes, 19)
                            val encW = Binary.getU32BE (hdrBytes, 56)
                          in
                            if not (SqliteJournal.isMemPath (#path p))
                               andalso not (!(#leavingWal p))
                               andalso encW = 0w0
                               andalso (wv = 2 orelse rv = 2)
                               andalso SqliteJournal.isValidPageSize psH
                            then
                              SOME psH
                            else
                              let
                                val hdr = wrapVfs (fn () => SqliteFormat.decodeDbHeader hdrBytes)
                                val vers = sliceFileVers hdrBytes
                                val versChanged =
                                  case !(#lastFileVers p) of
                                    NONE => true
                                  | SOME prevV => prevV <> vers
                              in
                                if not (SqliteJournal.isMemPath (#path p))
                                   andalso not (!(#leavingWal p))
                                   andalso (#writeVersion hdr = 2 orelse #readVersion hdr = 2)
                                then
                                  SOME (#pageSize hdr)
                                else
                                  (if versChanged orelse #pageSize hdr <> ps0 orelse pages0 <> !(#lastKnownPages p) then
                                     invalidateCache p
                                   else ();
                                   #pageSize p := #pageSize hdr;
                                   #lastFileVers p := SOME vers;
                                   NONE)
                              end
                          end
                        else
                          (invalidateCache p; #lastFileVers p := NONE; NONE)
                      end
                    else NONE
                in
                  case switchedWalOpt of
                    SOME walPs => switchToWal walPs
                  | NONE =>
                      let
                        val ps = !(#pageSize p)
                        val pages = pagesFromFileSize (fsz, ps)
                      in
                        #dbSizePages p := pages;
                        #lastKnownPages p := pages;
                        #inRead p := true
                      end
                end
            end
        in
          finishRollbackRead ()
          handle ex =>
            (if not (!(#inRead p)) andalso prevLevel = SqliteVfs.LockNone
                andalso !(#lockingMode p) = LockingNormal
                andalso !(#journalMode p) <> JournalWal
             then
               (releaseLock (p, SqliteVfs.LockNone) handle PagerError _ => ())
             else ();
             raise ex)
        end
    end

  fun endRead (p : pager) : unit =
    let
      val () = ensureOpen p
    in
      if !(#inWrite p) orelse not (!(#inRead p)) then ()
      else if !(#journalMode p) = JournalWal then
        (case !(#walHandle p) of
           SOME wh => wrapVfs (fn () => #endRead wh ())
         | NONE => ();
         #inRead p := false)
      else
        (if !(#lockingMode p) = LockingNormal then
           releaseLock (p, SqliteVfs.LockNone)
         else ();
         #inRead p := false)
    end

  fun getPage (p : pager, pgno : page_no) : Word8Vector.vector =
    let
      val () = ensureOpen p
      val () = validatePageNo (p, pgno)
    in
      case PageTable.find (#cacheMap p, pgno) of
        SOME (n as Node r) => (touchNode (p, n); !(#data r))
      | NONE =>
          let
            val bytes = readPageRaw (p, pgno)
          in
            putCacheNode (p, pgno, bytes, false);
            bytes
          end
    end

  fun beginWrite (p : pager) : unit =
    let
      val () = ensureOpen p
      val () =
        if #readOnly p then
          raise PagerError (SqliteVfs.IoAcces, "cannot begin write transaction on read-only pager")
        else ()
    in
      if !(#inWrite p) then ()
      else
        let
          val didBeginRead = not (!(#inRead p))
          val () = if didBeginRead then beginRead p else ()
          fun cleanupRead () =
            if didBeginRead then (endRead p handle PagerError _ => ()) else ()
        in
          if !(#journalMode p) = JournalWal then
            let
              val wh = openWalIfNeeded p
              val budgetUs = busyBudgetUs p
              fun tryWalWrite (elapsedUs : int, delayUs : int) : unit =
                let
                  val () =
                    wrapVfs (fn () => #beginWrite wh ())
                    handle ex =>
                      (cleanupRead ();
                       case ex of
                         PagerError (SqliteVfs.IoBusy, _) =>
                           if didBeginRead andalso budgetUs > 0 andalso elapsedUs < budgetUs then
                             let
                               val stepUs = Int.min (delayUs, budgetUs - elapsedUs)
                               val () = wrapVfs (fn () => SqliteVfs.sleepMicros (#vfs p, stepUs))
                               val () = beginRead p
                             in
                               tryWalWrite (elapsedUs + stepUs, Int.min (delayUs * 2, 10000))
                             end
                           else raise ex
                       | _ => raise ex)
                in
                  ()
                end
              val () = tryWalWrite (0, 500)
              val curPages = !(#dbSizePages p)
              val origCc =
                (if Word32.>= (curPages, 0w1) then
                   let
                     val pg1 = getPage (p, 0w1)
                   in
                     if hasHeaderMagic pg1 then SOME (Binary.getU32BE (pg1, 24))
                     else NONE
                   end
                 else NONE)
                handle ex =>
                  (wrapVfs (fn () => #rollback wh ()) handle PagerError _ => ();
                   cleanupRead ();
                   raise ex)
            in
              #origDbSizePages p := curPages;
              #txModified p := false;
              #origChangeCounter p := origCc;
              #inWrite p := true
            end
          else
            let
              val () =
                acquireLock (p, SqliteVfs.LockReserved)
                handle ex => (cleanupRead (); raise ex)
              val curPages = !(#dbSizePages p)
              val origCc =
                (if Word32.>= (curPages, 0w1) then
                   let
                     val pg1 = getPage (p, 0w1)
                   in
                     if hasHeaderMagic pg1 then SOME (Binary.getU32BE (pg1, 24))
                     else NONE
                   end
                 else NONE)
                handle ex => (releaseLock (p, SqliteVfs.LockShared) handle PagerError _ => (); cleanupRead (); raise ex)
              val jw =
                (wrapVfs (fn () =>
                  SqliteJournal.beginWriter
                    {vfs = #vfs p,
                     dbFile = #dbFile p,
                     dbPath = #path p,
                     mode = toJournalModeKind (!(#journalMode p)),
                     pageSize = !(#pageSize p),
                     initialDbPages = curPages}))
                handle ex =>
                  (releaseLock (p, SqliteVfs.LockShared) handle PagerError _ => ();
                   cleanupRead ();
                   raise ex)
            in
              #origDbSizePages p := curPages;
              #txModified p := false;
              #origChangeCounter p := origCc;
              #journalWriter p := SOME jw;
              #inWrite p := true
            end
        end
    end

  fun captureSavepointPreImage (p : pager, pgno : page_no) : unit =
    case !(#savepoints p) of
      [] => ()
    | sp :: _ =>
        if Word32.> (pgno, #savedPageCount sp) then ()
        else if PageMap.member (!(#preImages sp), pgno) orelse PageMap.member (!(#spilled sp), pgno) then ()
        else
          let
            val orig = readPageForPreImage (p, pgno)
            val totalMem =
              List.foldl (fn (f, acc) => acc + PageMap.size (!(#preImages f))) 0 (!(#savepoints p))
            val spillLimit = Int.max (!(#cachePages p) * 2, 64)
          in
            if totalMem >= spillLimit andalso not (SqliteJournal.isMemPath (#path p)) then
              let
                val sj = ensureSubjournal p
                val off = !(#nextOff sj)
                val ps = !(#pageSize p)
                val () = wrapVfs (fn () => SqliteVfs.writeAt (#file sj, off, orig))
              in
                #nextOff sj := Position.+ (off, Position.fromInt ps);
                #spilled sp := PageMap.insert (!(#spilled sp), pgno, off)
              end
            else
              #preImages sp := PageMap.insert (!(#preImages sp), pgno, SOME orig)
          end

  fun writePage (p : pager, pgno : page_no, bytes : Word8Vector.vector) : unit =
    let
      val () = ensureOpen p
      val () =
        if #readOnly p then
          raise PagerError (SqliteVfs.IoAcces, "cannot write on read-only pager")
        else if not (!(#inWrite p)) then
          raise PagerError (SqliteVfs.IoOther "pager", "writePage requires active write transaction")
        else ()
      val () = validatePageNo (p, pgno)
      val ps = !(#pageSize p)
      val () =
        if Word8Vector.length bytes = ps then ()
        else raise PagerError (SqliteVfs.IoOther "pager", "writePage length mismatch")
      val () = captureSavepointPreImage (p, pgno)
      val () =
        case !(#journalWriter p) of
          NONE => ()
        | SOME jw =>
            (wrapVfs (fn () => SqliteJournal.ensureStarted jw);
             if Word32.<= (pgno, !(#origDbSizePages p))
                andalso not (SqliteJournal.isJournaled (jw, pgno))
             then
               let
                 val orig = readPageForPreImage (p, pgno)
               in
                 wrapVfs (fn () => SqliteJournal.journalPage (jw, pgno, orig))
               end
             else ())
      val () = putCacheNode (p, pgno, bytes, true)
      val () =
        if Word32.> (pgno, !(#dbSizePages p)) then
          #dbSizePages p := pgno
        else ()
      val () = #txModified p := true
    in
      ()
    end

  fun allocatePage (p : pager) : page_no =
    let
      val () = ensureOpen p
      val () =
        if #readOnly p then
          raise PagerError (SqliteVfs.IoAcces, "cannot allocate page on read-only pager")
        else if not (!(#inWrite p)) then
          raise PagerError (SqliteVfs.IoOther "pager", "allocatePage requires active write transaction")
        else ()
      val ps = !(#pageSize p)
      val () =
        if Word32.>= (!(#dbSizePages p), 0wxFFFFFFFE) then
          raise PagerError (SqliteVfs.IoNoSpc, "database page count limit exceeded")
        else ()
      val lockPg = SqliteJournal.lockBytePage ps
      val cand0 = Word32.+ (!(#dbSizePages p), 0w1)
      val nextPg = if cand0 = lockPg then Word32.+ (cand0, 0w1) else cand0
      val zeroPage = Word8Vector.tabulate (ps, fn _ => 0w0)
      val () = writePage (p, nextPg, zeroPage)
    in
      nextPg
    end

  fun truncatePages (p : pager, n : Word32.word) : unit =
    let
      val () = ensureOpen p
      val () =
        if #readOnly p then
          raise PagerError (SqliteVfs.IoAcces, "cannot truncate read-only pager")
        else if not (!(#inWrite p)) then
          raise PagerError (SqliteVfs.IoOther "pager", "truncatePages requires active write transaction")
        else ()
      val () =
        case !(#savepoints p) of
          [] => ()
        | sp :: _ =>
            let
              val topBound = #savedPageCount sp
              val lockPg = SqliteJournal.lockBytePage (!(#pageSize p))
              fun captureDirty (curOpt : lru_node option) =
                case curOpt of
                  NONE => ()
                | SOME (Node r) =>
                    (if Word32.> (#pgno r, n) andalso Word32.<= (#pgno r, topBound)
                        andalso #pgno r <> lockPg
                     then captureSavepointPreImage (p, #pgno r)
                     else ();
                     captureDirty (!(#next r)))
            in
              captureDirty (!(#lruDirtyHead p))
            end
      fun collectAbove (curOpt : lru_node option, acc : lru_node list) : lru_node list =
        case curOpt of
          NONE => acc
        | SOME (nd as Node r) =>
            if Word32.> (#pgno r, n) then collectAbove (!(#next r), nd :: acc)
            else collectAbove (!(#next r), acc)
      val toDrop = collectAbove (!(#lruDirtyHead p), collectAbove (!(#lruCleanHead p), []))
      val () = List.app (fn nd => removeNode (p, nd)) toDrop
    in
      #dbSizePages p := n;
      #txModified p := true
    end

  fun collectDirtyPages (p : pager) : (page_no * Word8Vector.vector * lru_node) list =
    let
      fun loop (curOpt : lru_node option, acc : (page_no * Word8Vector.vector * lru_node) list) =
        case curOpt of
          NONE => acc
        | SOME (nd as Node r) =>
            loop (!(#next r), (#pgno r, !(#data r), nd) :: acc)
      val unsort = loop (!(#lruDirtyHead p), [])
    in
      ListSort.sort (fn ((a, _, _), (b, _, _)) => Word32.compare (a, b)) unsort
    end

  fun bumpChangeCounterIfNeeded (p : pager) : unit =
    if not (!(#txModified p)) then ()
    else if Word32.< (!(#dbSizePages p), 0w1) then ()
    else
      let
        val pg1 = getPage (p, 0w1)
      in
        if hasHeaderMagic pg1 then
          let
            val curCc = Binary.getU32BE (pg1, 24)
            val shouldBump =
              case !(#origChangeCounter p) of
                SOME orig => curCc = orig
              | NONE => true
          in
            if shouldBump then
              let
                val nextCc = Word32.+ (curCc, 0w1)
                val arr = Word8Array.array (Word8Vector.length pg1, 0w0)
                val () = Word8Array.copyVec {src = pg1, dst = arr, di = 0}
                val () = Binary.setU32BE (arr, 24, nextCc)
                val () = Binary.setU32BE (arr, 28, !(#dbSizePages p))
                val () = Binary.setU32BE (arr, 92, nextCc)
              in
                writePage (p, 0w1, Word8Array.vector arr)
              end
            else ()
          end
        else ()
      end

  fun journalTruncatedTail (p : pager, jw : SqliteJournal.writer) : unit =
    let
      val curPages = !(#dbSizePages p)
      val origPages = !(#origDbSizePages p)
      val lockPg = SqliteJournal.lockBytePage (!(#pageSize p))
      fun loop (pg : Word32.word) : unit =
        if Word32.> (pg, origPages) then ()
        else
          (if pg <> lockPg andalso not (SqliteJournal.isJournaled (jw, pg)) then
             let
               val orig = readPageForPreImage (p, pg)
             in
               wrapVfs (fn () => SqliteJournal.journalPage (jw, pg, orig))
             end
           else ();
           loop (Word32.+ (pg, 0w1)))
    in
      if Word32.< (curPages, origPages) then
        (wrapVfs (fn () => SqliteJournal.ensureStarted jw);
         loop (Word32.+ (curPages, 0w1)))
      else ()
    end

  fun commit (p : pager) : unit =
    let
      val () = ensureOpen p
      val () =
        if not (!(#inWrite p)) then
          raise PagerError (SqliteVfs.IoOther "pager", "no active write transaction")
        else ()
      val () = #savepoints p := []
      val () = closeSubjournal p
    in
      if !(#journalMode p) = JournalWal then
        let
          val wh = openWalIfNeeded p
          val () = bumpChangeCounterIfNeeded p
          val dirtyList = collectDirtyPages p
          val pagePairs = List.map (fn (pg, bs, _) => (pg, bs)) dirtyList
          val () = wrapVfs (fn () => #commit wh (pagePairs, !(#dbSizePages p), !(#txModified p)))
          val () = List.app (fn (_, _, nd) => markClean (p, nd)) dirtyList
          val () = #inWrite p := false
          val () = #inRead p := false
          val () = #txModified p := false
        in
          ()
        end
      else
        let
          val jwOpt = !(#journalWriter p)
          val syncKind = toJournalSyncKind (!(#synchronous p))
        in
          if not (!(#txModified p)) then
            (case jwOpt of
               SOME jw => wrapVfs (fn () => SqliteJournal.closeWriterAborted jw)
             | NONE => ();
             #journalWriter p := NONE;
             if !(#lockingMode p) = LockingNormal then
               releaseLock (p, SqliteVfs.LockNone)
             else ();
             #inWrite p := false;
             #inRead p := false)
          else
            let
              val () = bumpChangeCounterIfNeeded p
              val () =
                case jwOpt of
                  SOME jw => journalTruncatedTail (p, jw)
                | NONE => ()
              val () =
                case jwOpt of
                  SOME jw => wrapVfs (fn () => SqliteJournal.syncJournal (jw, syncKind, true))
                | NONE => ()
              val () = acquireLock (p, SqliteVfs.LockExclusive)
              val dirtyList = collectDirtyPages p
              val ps = !(#pageSize p)
              val () =
                List.app (fn (pgno, bytes, nd) =>
                  (wrapVfs (fn () =>
                     SqliteVfs.writeAt (#dbFile p, SqliteJournal.pageOffset (pgno, ps), bytes));
                   markClean (p, nd)))
                  dirtyList
              val () =
                let
                  val targetSz = SqliteJournal.dbByteSize (!(#dbSizePages p), ps)
                  val curSz = wrapVfs (fn () => SqliteVfs.fileSize (#dbFile p))
                in
                  if Position.> (curSz, targetSz) then
                    wrapVfs (fn () => SqliteVfs.truncate (#dbFile p, targetSz))
                  else ()
                end
              val () =
                case !(#synchronous p) of
                  SyncOff => ()
                | SyncNormal => wrapVfs (fn () => SqliteVfs.sync (#dbFile p, SqliteVfs.SyncNormal))
                | _ => wrapVfs (fn () => SqliteVfs.sync (#dbFile p, SqliteVfs.SyncFull))
              val () =
                case jwOpt of
                  SOME jw => wrapVfs (fn () => SqliteJournal.finishCommit (jw, syncKind))
                | NONE => ()
              val () = #journalWriter p := NONE
              val () =
                if Word32.>= (!(#dbSizePages p), 0w1) then
                  let
                    val pg1 = getPage (p, 0w1)
                  in
                    if hasHeaderMagic pg1 then #lastFileVers p := SOME (sliceFileVers pg1)
                    else #lastFileVers p := NONE
                  end
                else #lastFileVers p := NONE
              val () = #lastKnownPages p := !(#dbSizePages p)
              val () =
                if !(#lockingMode p) = LockingNormal then
                  releaseLock (p, SqliteVfs.LockNone)
                else ()
            in
              #txModified p := false;
              #inWrite p := false;
              #inRead p := false
            end
        end
    end

  fun rollback (p : pager) : unit =
    let
      val () = ensureOpen p
    in
      if not (!(#inWrite p)) then
        (if !(#inRead p) then endRead p else ())
      else
        let
          val () = #savepoints p := []
          val () = closeSubjournal p
        in
          if !(#journalMode p) = JournalWal then
            (case !(#walHandle p) of
               SOME wh => wrapVfs (fn () => #rollback wh ())
             | NONE => ();
             invalidateCache p;
             #dbSizePages p := !(#origDbSizePages p);
             #txModified p := false;
             #inWrite p := false;
             #inRead p := false)
          else
            let
              val syncKind = toJournalSyncKind (!(#synchronous p))
              fun cleanupRollbackState () =
                (invalidateCache p;
                 #dbSizePages p := !(#origDbSizePages p);
                 #lastKnownPages p := !(#origDbSizePages p);
                 #lastFileVers p := NONE;
                 if !(#lockingMode p) = LockingNormal then
                   (releaseLock (p, SqliteVfs.LockNone) handle PagerError _ => ())
                 else ();
                 #txModified p := false;
                 #inWrite p := false;
                 #inRead p := false)
              val () =
                case !(#journalWriter p) of
                  SOME jw =>
                    ((wrapVfs (fn () => SqliteJournal.playbackWriter (jw, syncKind));
                      #journalWriter p := NONE)
                     handle ex =>
                       (SqliteJournal.closeWriterAborted jw;
                        #journalWriter p := NONE;
                        cleanupRollbackState ();
                        raise ex))
                | NONE => ()
            in
              cleanupRollbackState ()
            end
        end
    end

  fun savepoint (p : pager) : int =
    let
      val () = ensureOpen p
      val () =
        if #readOnly p then
          raise PagerError (SqliteVfs.IoAcces, "cannot open savepoint on read-only pager")
        else ()
      val () = if not (!(#inWrite p)) then beginWrite p else ()
      val spId = !(#nextSavepointId p)
      val () = #nextSavepointId p := spId + 1
      val frame : savepoint_frame =
        {id = spId,
         savedPageCount = !(#dbSizePages p),
         preImages = ref PageMap.empty,
         spilled = ref PageMap.empty}
    in
      #savepoints p := frame :: !(#savepoints p);
      spId
    end

  fun mergeIntoParent (child : savepoint_frame, parent : savepoint_frame) : unit =
    let
      val pCount = #savedPageCount parent
    in
      PageMap.appi (fn (pgno, opt) =>
        if Word32.<= (pgno, pCount)
           andalso not (PageMap.member (!(#preImages parent), pgno))
           andalso not (PageMap.member (!(#spilled parent), pgno))
        then
          #preImages parent := PageMap.insert (!(#preImages parent), pgno, opt)
        else ()) (!(#preImages child));
      PageMap.appi (fn (pgno, off) =>
        if Word32.<= (pgno, pCount)
           andalso not (PageMap.member (!(#preImages parent), pgno))
           andalso not (PageMap.member (!(#spilled parent), pgno))
        then
          #spilled parent := PageMap.insert (!(#spilled parent), pgno, off)
        else ()) (!(#spilled child))
    end

  fun releaseSavepoint (p : pager, targetId : int) : unit =
    let
      val () = ensureOpen p
      fun splitAt (frames : savepoint_frame list, dropped : savepoint_frame list) =
        case frames of
          [] => raise PagerError (SqliteVfs.IoOther "savepoint", "unknown savepoint id")
        | f :: rest =>
            if #id f = targetId then (f :: dropped, rest)
            else splitAt (rest, f :: dropped)
      val (oldestToNewest, remaining) = splitAt (!(#savepoints p), [])
    in
      case remaining of
        [] =>
          (#savepoints p := [];
           closeSubjournal p)
      | parent :: _ =>
          (List.app (fn ch => mergeIntoParent (ch, parent)) oldestToNewest;
           #savepoints p := remaining)
    end

  fun rollbackToSavepoint (p : pager, targetId : int) : unit =
    let
      val () = ensureOpen p
      fun splitTo (frames : savepoint_frame list, newerAcc : savepoint_frame list) =
        case frames of
          [] => raise PagerError (SqliteVfs.IoOther "savepoint", "unknown savepoint id")
        | f :: rest =>
            if #id f = targetId then (List.rev newerAcc, f, rest)
            else splitTo (rest, f :: newerAcc)
      val (newestFirst, targetFrame, olderRest) = splitTo (!(#savepoints p), [])
      val ps = !(#pageSize p)
      fun applyFrame (f : savepoint_frame) : unit =
        (PageMap.appi (fn (pgno, opt) =>
           case opt of
             SOME bytes => putCacheNode (p, pgno, bytes, true)
           | NONE =>
               (case PageTable.find (#cacheMap p, pgno) of
                  SOME nd => removeNode (p, nd)
                | NONE => ())) (!(#preImages f));
         case !(#subjournal p) of
           NONE => ()
         | SOME sj =>
             PageMap.appi (fn (pgno, off) =>
               let
                 val bytes = wrapVfs (fn () => SqliteVfs.readAt (#file sj, off, ps))
               in
                 putCacheNode (p, pgno, bytes, true)
               end) (!(#spilled f)))
      val () = List.app applyFrame newestFirst
      val () = applyFrame targetFrame
      val restoredPages = #savedPageCount targetFrame
      fun dropAbove (curOpt : lru_node option, acc : lru_node list) : lru_node list =
        case curOpt of
          NONE => acc
        | SOME (nd as Node r) =>
            if Word32.> (#pgno r, restoredPages) then dropAbove (!(#next r), nd :: acc)
            else dropAbove (!(#next r), acc)
      val aboveNodes = dropAbove (!(#lruDirtyHead p), dropAbove (!(#lruCleanHead p), []))
      val () = List.app (fn nd => removeNode (p, nd)) aboveNodes
    in
      #dbSizePages p := restoredPages;
      #preImages targetFrame := PageMap.empty;
      #spilled targetFrame := PageMap.empty;
      #savepoints p := targetFrame :: olderRest;
      if null olderRest then () else ()
    end

  fun checkpoint (p : pager, mode : checkpoint_mode) : checkpoint_result =
    let
      val () = ensureOpen p
    in
      case !(#walHandle p) of
        SOME wh => wrapVfs (fn () => #checkpoint wh mode)
      | NONE =>
          if !(#journalMode p) = JournalWal then
            let val wh = openWalIfNeeded p
            in wrapVfs (fn () => #checkpoint wh mode)
            end
          else
            {busy = false, logFrames = 0, checkpointedFrames = 0}
    end

  fun dbHeader (p : pager) : SqliteFormat.db_header =
    let
      val () = ensureOpen p
    in
      if !(#dbSizePages p) = 0w0 then
        SqliteFormat.defaultHeader {pageSize = !(#pageSize p), encoding = SqliteValue.Utf8}
      else
        let
          val pg1 = getPage (p, 0w1)
        in
          wrapVfs (fn () => SqliteFormat.decodeDbHeader pg1)
        end
    end

  fun setDbHeader (p : pager, hdr : SqliteFormat.db_header) : unit =
    let
      val () = ensureOpen p
      val () =
        if #readOnly p then
          raise PagerError (SqliteVfs.IoAcces, "cannot update DB header on read-only pager")
        else if not (!(#inWrite p)) then
          raise PagerError (SqliteVfs.IoOther "pager", "setDbHeader requires active write transaction")
        else ()
      val () =
        if !(#dbSizePages p) = 0w0 then
          #pageSize p := #pageSize hdr
        else if #pageSize hdr <> !(#pageSize p) then
          raise PagerError (SqliteVfs.IoOther "pager", "cannot change pageSize on non-empty database")
        else ()
      val hdrBytes = wrapVfs (fn () => SqliteFormat.encodeDbHeader hdr)
      val ps = !(#pageSize p)
      val basePg1 =
        if Word32.>= (!(#dbSizePages p), 0w1) then getPage (p, 0w1)
        else Word8Vector.tabulate (ps, fn _ => 0w0)
      val arr = Word8Array.array (ps, 0w0)
      val () = Word8Array.copyVec {src = basePg1, dst = arr, di = 0}
      val () = Word8Array.copyVec {src = hdrBytes, dst = arr, di = 0}
    in
      writePage (p, 0w1, Word8Array.vector arr)
    end

  fun setJournalMode (p : pager, mode : journal_mode) : journal_mode =
    let
      val () = ensureOpen p
      val () =
        if !(#inWrite p) then
          raise PagerError (SqliteVfs.IoOther "pager", "cannot change journal_mode during write transaction")
        else ()
      val cur = !(#journalMode p)
    in
      if SqliteJournal.isMemPath (#path p) then
        let
          val nextM =
            case mode of
              JournalOff => JournalOff
            | _ => JournalMemory
        in
          #journalMode p := nextM;
          nextM
        end
      else if cur = mode then cur
      else if #readOnly p then cur
      else
        case mode of
          JournalWal =>
            let
              val () = if !(#inRead p) then endRead p else ()
              val () =
                (beginWrite p;
                 (if Word32.>= (!(#dbSizePages p), 0w1) andalso hasHeaderMagic (getPage (p, 0w1)) then
                    let
                      val hdr = dbHeader p
                    in
                      if #writeVersion hdr <> 2 orelse #readVersion hdr <> 2 then
                        setDbHeader (p,
                          {pageSize = #pageSize hdr,
                           writeVersion = 2,
                           readVersion = 2,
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
                           userVersion = #userVersion hdr,
                           incrementalVacuum = #incrementalVacuum hdr,
                           applicationId = #applicationId hdr,
                           versionValidFor = #versionValidFor hdr,
                           sqliteVersionNumber = #sqliteVersionNumber hdr})
                      else ()
                    end
                  else
                    let
                      val ps = !(#pageSize p)
                      val hdr0 = SqliteFormat.defaultHeader {pageSize = ps, encoding = SqliteValue.Utf8}
                      val newHdr : SqliteFormat.db_header =
                        {pageSize = #pageSize hdr0,
                         writeVersion = 2,
                         readVersion = 2,
                         reservedSpace = #reservedSpace hdr0,
                         maxEmbeddedPayloadFrac = #maxEmbeddedPayloadFrac hdr0,
                         minEmbeddedPayloadFrac = #minEmbeddedPayloadFrac hdr0,
                         leafPayloadFrac = #leafPayloadFrac hdr0,
                         fileChangeCounter =
                           if #fileChangeCounter hdr0 = 0w0 then 0w1 else #fileChangeCounter hdr0,
                         databaseSizePages = 0w1,
                         firstFreelistTrunk = #firstFreelistTrunk hdr0,
                         totalFreelistPages = #totalFreelistPages hdr0,
                         schemaCookie = #schemaCookie hdr0,
                         schemaFormat = 0w4,
                         defaultCacheSize = #defaultCacheSize hdr0,
                         largestRootPage = #largestRootPage hdr0,
                         textEncoding = #textEncoding hdr0,
                         userVersion = #userVersion hdr0,
                         incrementalVacuum = #incrementalVacuum hdr0,
                         applicationId = #applicationId hdr0,
                         versionValidFor = #versionValidFor hdr0,
                         sqliteVersionNumber = #sqliteVersionNumber hdr0}
                      val leafHdr =
                        SqliteFormat.encodePageHeader
                          {kind = SqliteFormat.LeafTable,
                           firstFreeblock = 0,
                           cellCount = 0,
                           cellContentStart = ps - #reservedSpace newHdr,
                           fragmentedFreeBytes = 0,
                           rightMostChild = NONE}
                    in
                      setDbHeader (p, newHdr);
                      let
                        val pg1 = getPage (p, 0w1)
                        val arr = Word8Array.array (ps, 0w0)
                      in
                        Word8Array.copyVec {src = pg1, dst = arr, di = 0};
                        Word8Array.copyVec {src = leafHdr, dst = arr, di = SqliteFormat.headerSize};
                        writePage (p, 0w1, Word8Array.vector arr)
                      end
                    end;
                  commit p)
                 handle ex => (rollback p handle PagerError _ => (); raise ex))
              val () = #journalMode p := JournalWal
              val _ = openWalIfNeeded p
            in
              JournalWal
            end
        | _ =>
            let
              val () = if !(#inRead p) then endRead p else ()
              val () =
                if cur = JournalWal then
                  (case !(#walHandle p) of
                     SOME wh =>
                       let
                         val res = wrapVfs (fn () => #checkpoint wh CheckpointFull)
                       in
                         if #busy res then
                           raise PagerError (SqliteVfs.IoBusy, "cannot leave WAL mode while checkpoint busy")
                         else
                           (wrapVfs (fn () => #close wh true);
                            #walHandle p := NONE)
                       end
                   | NONE => ();
                   #journalMode p := mode;
                   invalidateCache p;
                   let
                     val fsz = wrapVfs (fn () => SqliteVfs.fileSize (#dbFile p))
                     val ps = !(#pageSize p)
                     val pages = pagesFromFileSize (fsz, ps)
                   in
                     #dbSizePages p := pages;
                     #lastKnownPages p := pages
                   end;
                   #leavingWal p := true;
                   ((beginWrite p;
                     if Word32.>= (!(#dbSizePages p), 0w1) andalso hasHeaderMagic (getPage (p, 0w1)) then
                       let
                         val hdr = dbHeader p
                       in
                         if #writeVersion hdr <> 1 orelse #readVersion hdr <> 1 then
                           setDbHeader (p,
                             {pageSize = #pageSize hdr,
                              writeVersion = 1,
                              readVersion = 1,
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
                              userVersion = #userVersion hdr,
                              incrementalVacuum = #incrementalVacuum hdr,
                              applicationId = #applicationId hdr,
                              versionValidFor = #versionValidFor hdr,
                              sqliteVersionNumber = #sqliteVersionNumber hdr})
                         else ()
                       end
                     else ();
                     commit p;
                     #leavingWal p := false)
                    handle ex =>
                      (#leavingWal p := false;
                       (rollback p handle PagerError _ => ());
                       #journalMode p := JournalWal;
                       raise ex)))
                else ()
              val jPath = SqliteJournal.journalPath (#path p)
              val () =
                if (mode = JournalDelete orelse mode = JournalMemory orelse mode = JournalOff)
                   andalso wrapVfs (fn () => SqliteVfs.fileExists (#vfs p, jPath))
                   andalso not (wrapVfs (fn () => SqliteVfs.checkReservedLock (#dbFile p)))
                then
                  (wrapVfs (fn () => SqliteVfs.deleteFile (#vfs p, jPath, false))
                   handle PagerError _ => ())
                else ()
            in
              #journalMode p := mode;
              mode
            end
    end

  fun closePager (p : pager) : unit =
    if !(#closed p) then ()
    else
      ((if !(#inWrite p) then (rollback p handle PagerError _ => ())
        else if !(#inRead p) then (endRead p handle PagerError _ => ())
        else ());
       closeSubjournal p;
       (case !(#walHandle p) of
          SOME wh =>
            (wrapVfs (fn () => #close wh false)
             handle PagerError _ => ();
             #walHandle p := NONE)
        | NONE => ());
       (releaseLock (p, SqliteVfs.LockNone) handle PagerError _ => ());
       (wrapVfs (fn () => SqliteVfs.closeFile (#dbFile p)) handle PagerError _ => ());
       invalidateCache p;
       #closed p := true)

  fun vfs (p : pager) : SqliteVfs.vfs = #vfs p
  fun dbPath (p : pager) : string = #path p
  fun samePager (a : pager, b : pager) : bool = #closed a = #closed b
  fun isReadOnly (p : pager) : bool = #readOnly p
  fun inRead (p : pager) : bool = !(#inRead p)
  fun inWrite (p : pager) : bool = !(#inWrite p)
  fun busyTimeoutMs (p : pager) : int = !(#busyTimeoutMs p)
  fun setBusyTimeoutMs (p : pager, ms : int) : unit = #busyTimeoutMs p := ms

  fun prepareMasterCommit (p : pager, masterPath : string) : unit =
    let
      val () = ensureOpen p
      val () =
        if not (!(#inWrite p)) then
          raise PagerError (SqliteVfs.IoOther "pager", "no active write transaction")
        else ()
      val () = #savepoints p := []
      val () = closeSubjournal p
    in
      if not (!(#txModified p)) orelse !(#journalMode p) = JournalWal then ()
      else
        let
          val jwOpt = !(#journalWriter p)
          val syncKind = toJournalSyncKind (!(#synchronous p))
          val () = bumpChangeCounterIfNeeded p
          val () =
            case jwOpt of
              SOME jw =>
                (journalTruncatedTail (p, jw);
                 wrapVfs (fn () => SqliteJournal.writeMasterTrailer (jw, masterPath));
                 wrapVfs (fn () => SqliteJournal.syncJournal (jw, syncKind, true)))
            | NONE => ()
          val () = acquireLock (p, SqliteVfs.LockExclusive)
          val dirtyList = collectDirtyPages p
          val ps = !(#pageSize p)
          val () =
            List.app (fn (pgno, bytes, nd) =>
              (wrapVfs (fn () =>
                 SqliteVfs.writeAt (#dbFile p, SqliteJournal.pageOffset (pgno, ps), bytes));
               markClean (p, nd)))
              dirtyList
          val () =
            let
              val targetSz = SqliteJournal.dbByteSize (!(#dbSizePages p), ps)
              val curSz = wrapVfs (fn () => SqliteVfs.fileSize (#dbFile p))
            in
              if Position.> (curSz, targetSz) then
                wrapVfs (fn () => SqliteVfs.truncate (#dbFile p, targetSz))
              else ()
            end
          val () =
            case !(#synchronous p) of
              SyncOff => ()
            | SyncNormal => wrapVfs (fn () => SqliteVfs.sync (#dbFile p, SqliteVfs.SyncNormal))
            | _ => wrapVfs (fn () => SqliteVfs.sync (#dbFile p, SqliteVfs.SyncFull))
        in
          ()
        end
    end

  fun finishMasterCommit (p : pager) : unit =
    let
      val () = ensureOpen p
    in
      if not (!(#inWrite p)) then ()
      else if !(#journalMode p) = JournalWal then
        commit p
      else
        let
          val syncKind = toJournalSyncKind (!(#synchronous p))
          val () =
            case !(#journalWriter p) of
              SOME jw => wrapVfs (fn () => SqliteJournal.finishCommit (jw, syncKind))
            | NONE => ()
          val () = #journalWriter p := NONE
          val () =
            if Word32.>= (!(#dbSizePages p), 0w1) then
              let
                val pg1 = getPage (p, 0w1)
              in
                if hasHeaderMagic pg1 then #lastFileVers p := SOME (sliceFileVers pg1)
                else #lastFileVers p := NONE
              end
            else #lastFileVers p := NONE
          val () = #lastKnownPages p := !(#dbSizePages p)
          val () =
            if !(#lockingMode p) = LockingNormal then
              releaseLock (p, SqliteVfs.LockNone)
            else ()
        in
          #txModified p := false;
          #inWrite p := false;
          #inRead p := false
        end
    end
end

(* Transactional page cache, rollback journal, Write-Ahead Log (`WAL`),
   binary-compatible `-shm` WAL-index, hot-journal/WAL crash recovery, and
   nested savepoints.

   Implements: SQLITE_PAGER *)
structure SqlitePager : SQLITE_PAGER =
struct
  type page_no = SqlitePagerInternal.page_no

  datatype journal_mode = datatype SqlitePagerInternal.journal_mode
  datatype synchronous = datatype SqlitePagerInternal.synchronous
  datatype locking_mode = datatype SqlitePagerInternal.locking_mode
  datatype checkpoint_mode = datatype SqlitePagerInternal.checkpoint_mode

  type checkpoint_result = SqlitePagerInternal.checkpoint_result
  type pager_config = SqlitePagerInternal.pager_config
  type pager = SqlitePagerInternal.pager

  exception PagerError = SqlitePagerInternal.PagerError

  val openPager = SqlitePagerInternal.openPager
  val closePager = SqlitePagerInternal.closePager
  val pageSize = SqlitePagerInternal.pageSize
  val pageCount = SqlitePagerInternal.pageCount
  val journalMode = SqlitePagerInternal.journalMode
  val setJournalMode = SqlitePagerInternal.setJournalMode
  val setSynchronous = SqlitePagerInternal.setSynchronous
  val setCachePages = SqlitePagerInternal.setCachePages
  val setLockingMode = SqlitePagerInternal.setLockingMode
  val beginRead = SqlitePagerInternal.beginRead
  val beginWrite = SqlitePagerInternal.beginWrite
  val commit = SqlitePagerInternal.commit
  val rollback = SqlitePagerInternal.rollback
  val endRead = SqlitePagerInternal.endRead
  val savepoint = SqlitePagerInternal.savepoint
  val releaseSavepoint = SqlitePagerInternal.releaseSavepoint
  val rollbackToSavepoint = SqlitePagerInternal.rollbackToSavepoint
  val getPage = SqlitePagerInternal.getPage
  val writePage = SqlitePagerInternal.writePage
  val allocatePage = SqlitePagerInternal.allocatePage
  val truncatePages = SqlitePagerInternal.truncatePages
  val checkpoint = SqlitePagerInternal.checkpoint
  val dbHeader = SqlitePagerInternal.dbHeader
  val setDbHeader = SqlitePagerInternal.setDbHeader
end
