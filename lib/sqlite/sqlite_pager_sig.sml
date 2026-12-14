(* file: lib/sqlite/sqlite_pager_sig.sml *)
(* Transactional page cache, rollback journal, Write-Ahead Log (`WAL`),
   binary-compatible `-shm` WAL-index, hot-journal/WAL crash recovery, and
   nested savepoints.

   Area: Databases *)
signature SQLITE_PAGER =
sig
  (* 1-based SQLite page number (`1` is Page 1 carrying the 100-byte header). *)
  type page_no = Word32.word

  (* Supported SQLite journal modes. *)
  datatype journal_mode =
      JournalDelete
    | JournalTruncate
    | JournalPersist
    | JournalMemory
    | JournalWal
    | JournalOff

  (* Durability fsync policy (`PRAGMA synchronous`). *)
  datatype synchronous =
      SyncOff
    | SyncNormal
    | SyncFull
    | SyncExtra

  (* Connection locking mode (`PRAGMA locking_mode`). *)
  datatype locking_mode =
      LockingNormal
    | LockingExclusive

  (* WAL checkpoint aggressiveness (`PRAGMA wal_checkpoint(...)`). *)
  datatype checkpoint_mode =
      CheckpointPassive
    | CheckpointFull
    | CheckpointRestart
    | CheckpointTruncate

  (* Outcome reported by `checkpoint`. *)
  type checkpoint_result =
    {busy : bool,
     logFrames : int,
     checkpointedFrames : int}

  (* Configuration for opening a pager instance. *)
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

  (* An open transactional pager handle. *)
  type pager

  (* Raised on pager I/O, locking, or corruption errors. *)
  exception PagerError of SqliteVfs.io_error_kind * string

  (* `openPager cfg` opens the database file on `#vfs cfg` (detecting existing
     page size, WAL mode, and any hot journal). *)
  val openPager : pager_config -> pager

  (* `closePager p` rolls back any active transaction, checkpoints if exclusive
     or last WAL connection, and closes all file and `-shm` handles. *)
  val closePager : pager -> unit

  (* `pageSize p` is the database page size in bytes (`512..65536`). *)
  val pageSize : pager -> int

  (* `pageCount p` is the logical database size in pages for the current snapshot. *)
  val pageCount : pager -> Word32.word

  (* `journalMode p` is the active journal mode of `p`. *)
  val journalMode : pager -> journal_mode

  (* `setJournalMode (p, mode)` switches `p` to `mode` (updating header
     versions `1 <-> 2` when entering/leaving WAL) and returns the active mode. *)
  val setJournalMode : pager * journal_mode -> journal_mode

  (* `setSynchronous (p, s)` updates the fsync durability policy of `p`. *)
  val setSynchronous : pager * synchronous -> unit

  (* `setCachePages (p, n)` bounds the LRU page cache to at most `n` clean pages. *)
  val setCachePages : pager * int -> unit

  (* `setLockingMode (p, m)` sets `LockingNormal` or `LockingExclusive`. *)
  val setLockingMode : pager * locking_mode -> locking_mode

  (* `beginRead p` acquires a consistent read snapshot (SHARED lock or WAL
     read mark, recovering any hot journal or unindexed WAL frames first). *)
  val beginRead : pager -> unit

  (* `beginWrite p` acquires a write transaction (RESERVED/EXCLUSIVE or
     `WAL_WRITE_LOCK`). *)
  val beginWrite : pager -> unit

  (* `commit p` atomically commits all dirty pages via the active journal or WAL. *)
  val commit : pager -> unit

  (* `rollback p` discards dirty pages and restores pre-transaction state. *)
  val rollback : pager -> unit

  (* `endRead p` releases the active read snapshot when no write is open. *)
  val endRead : pager -> unit

  (* `savepoint p` opens a nested statement/savepoint journal and returns its
     savepoint id. *)
  val savepoint : pager -> int

  (* `releaseSavepoint (p, id)` merges savepoint `id` (and nested children)
     into its parent transaction. *)
  val releaseSavepoint : pager * int -> unit

  (* `rollbackToSavepoint (p, id)` restores pages modified since `id` while
     keeping savepoint `id` active. *)
  val rollbackToSavepoint : pager * int -> unit

  (* `getPage (p, pgno)` reads page `pgno` from cache, WAL, or database file. *)
  val getPage : pager * page_no -> Word8Vector.vector

  (* `writePage (p, pgno, bytes)` journals the original page (in rollback mode)
     and marks `pgno` dirty with `bytes` (length must equal `pageSize p`). *)
  val writePage : pager * page_no * Word8Vector.vector -> unit

  (* `allocatePage p` extends the database by one page and returns its number,
     skipping the 1 GiB lock-byte page automatically. *)
  val allocatePage : pager -> page_no

  (* `truncatePages (p, n)` shrinks the logical database size to `n` pages. *)
  val truncatePages : pager * Word32.word -> unit

  (* `checkpoint (p, mode)` transfers committed WAL frames back into the main
     database file according to `mode`. *)
  val checkpoint : pager * checkpoint_mode -> checkpoint_result

  (* `dbHeader p` returns the decoded 100-byte database header of Page 1. *)
  val dbHeader : pager -> SqliteFormat.db_header

  (* `setDbHeader (p, hdr)` updates the 100-byte database header on Page 1. *)
  val setDbHeader : pager * SqliteFormat.db_header -> unit
end
