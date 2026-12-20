(* file: lib/sqlite/sqlite_vfs_sig.sml *)
(* Pluggable Virtual File System (`DiskVfs`, `MemVfs`, and Antithesis-style
   `SimVfs` deterministic crash and fault-injection simulator).

   Every storage, fsync, byte-range locking, and WAL-index shared-memory
   operation in `lib/sqlite` passes through this interface.

   Area: Databases *)
signature SQLITE_VFS =
sig
  (* File open flags matching SQLite VFS semantics. *)
  datatype open_flag =
      ReadOnly
    | ReadWrite
    | Create
    | Exclusive
    | MainDb
    | MainJournal
    | TempDb
    | Wal
    | Subjournal

  (* The five SQLite rollback-journal advisory lock levels. *)
  datatype lock_level =
      LockNone
    | LockShared
    | LockReserved
    | LockPending
    | LockExclusive

  (* Durability level requested by `sync`. *)
  datatype sync_mode =
      SyncNormal
    | SyncFull
    | SyncDataOnly

  (* WAL-index (`-shm`) byte-range lock operations. *)
  datatype shm_lock_op =
      ShmLockShared
    | ShmLockExclusive
    | ShmUnlockShared
    | ShmUnlockExclusive

  (* Structured VFS I/O and locking failure classes. *)
  datatype io_error_kind =
      IoRead
    | IoShortRead
    | IoWrite
    | IoFsync
    | IoDirFsync
    | IoTruncate
    | IoFstat
    | IoLock
    | IoBusy
    | IoNoSpc
    | IoAcces
    | IoCorrupt
    | IoShmMap
    | IoShmLock
    | IoOther of string

  (* Raised by VFS operations on I/O, permission, or space errors. *)
  exception VfsError of io_error_kind * string

  (* An open VFS file handle. *)
  type file

  (* A mapped shared-memory WAL-index (`-shm`) region. *)
  type shm_region

  (* A Virtual File System backend instance. *)
  type vfs

  (* Configuration for deterministic simulation and fault injection (`SimVfs`). *)
  type sim_config =
    {seed : Word64.word,
     sectorSize : int,
     failAfterWrites : int option,
     failAfterSyncs : int option,
     ioErrorRatePpm : int,
     shortReadRatePpm : int,
     enospcLimitBytes : Position.int option,
     tearSectorOnCrash : bool,
     reorderUnflushed : bool}

  (* Counters collected by a `SimVfs` simulation environment. *)
  type sim_stats =
    {reads : int,
     writes : int,
     syncs : int,
     dirSyncs : int,
     truncates : int,
     lockOps : int,
     injectedFaults : int,
     crashes : int}

  (* Controller handle for inspecting and crashing a simulated disk environment. *)
  type sim_env

  (* `defaultSimConfig seed` is a clean `SimVfs` config with 512-byte sectors,
     zero fault rates, torn sectors enabled on crash, and volatile write reordering.

     Example: `#sectorSize (SqliteVfs.defaultSimConfig 0w1) = 512` *)
  val defaultSimConfig : Word64.word -> sim_config

  (* `diskVfs ()` is the production OS filesystem VFS backed by `Posix` and `Shm`
     with a process-local `(dev, ino)` lock table. *)
  val diskVfs : unit -> vfs

  (* `memVfs ()` is a pure in-memory VFS with shared-memory and advisory lock
     emulation for `:memory:` and named in-memory databases. *)
  val memVfs : unit -> vfs

  (* `simVfs cfg` constructs a deterministic simulated filesystem separating
     volatile page cache from durable disk sectors. *)
  val simVfs : sim_config -> sim_env * vfs

  (* `simPowerCut env` simulates instantaneous power loss on `env`.

     Drops all un-fsynced writes and directory mutations (with optional torn
     512-byte sectors) and forcibly invalidates all open handles and locks. *)
  val simPowerCut : sim_env -> unit

  (* `simStats env` returns the operation and injected-fault counters of `env`. *)
  val simStats : sim_env -> sim_stats

  (* `simSetConfig (env, cfg)` updates fault-injection parameters on `env`. *)
  val simSetConfig : sim_env * sim_config -> unit

  (* `simSnapshotDisk env` returns every durable file on the simulated disk as
     `(path, bytes)` for inspection or cross-checking with C SQLite 3. *)
  val simSnapshotDisk : sim_env -> (string * Word8Vector.vector) list

  (* `openFile (v, path, flags)` opens or creates `path` on VFS `v`.

     Raises `VfsError` on failure. *)
  val openFile : vfs * string * open_flag list -> file

  (* `closeFile f` closes `f` and releases its locks safely without dropping
     locks held by sibling descriptors on the same inode. *)
  val closeFile : file -> unit

  (* `readAt (f, offset, len)` reads up to `len` bytes starting at `offset`.

     Zero-fills short reads past EOF per SQLite VFS semantics or raises
     `VfsError (IoShortRead, ...)` when configured. *)
  val readAt : file * Position.int * int -> Word8Vector.vector

  (* `writeAt (f, offset, bytes)` writes all bytes at `offset`.

     Raises `VfsError` on short write, `ENOSPC`, or I/O error. *)
  val writeAt : file * Position.int * Word8Vector.vector -> unit

  (* `truncate (f, size)` sets the length of `f` to `size` bytes. *)
  val truncate : file * Position.int -> unit

  (* `sync (f, mode)` flushes file data to durable storage. *)
  val sync : file * sync_mode -> unit

  (* `fileSize f` returns the current byte length of `f`. *)
  val fileSize : file -> Position.int

  (* `lock (f, level)` attempts to upgrade `f`'s advisory lock to `level`,
     returning `false` if another connection holds a conflicting lock. *)
  val lock : file * lock_level -> bool

  (* `unlock (f, level)` downgrades `f`'s advisory lock to `level`. *)
  val unlock : file * lock_level -> unit

  (* `checkReservedLock f` is `true` if any connection holds a `LockReserved`
     or stronger lock on `f`. *)
  val checkReservedLock : file -> bool

  (* `shmMap (f, regionIdx, regionSize, extend)` maps 32 KiB `-shm` region
     `regionIdx` associated with database file `f`. *)
  val shmMap : file * int * int * bool -> shm_region

  (* `shmUnmap (f, deleteFlag)` unmaps all `-shm` regions of `f`, unlinking
     the `-shm` file when `deleteFlag` is `true`. *)
  val shmUnmap : file * bool -> unit

  (* `shmLock (f, offset, count, lockOp)` acquires or releases `count` WAL-index
     lock slots starting at `offset` (`0..7`), returning `false` if busy. *)
  val shmLock : file * int * int * shm_lock_op -> bool

  (* `shmRead (r, off, len)` copies `len` bytes from `-shm` region `r` at `off`. *)
  val shmRead : shm_region * int * int -> Word8Vector.vector

  (* `shmWrite (r, off, bytes)` writes `bytes` into `-shm` region `r` at `off`. *)
  val shmWrite : shm_region * int * Word8Vector.vector -> unit

  (* `shmLoad32 (r, off)` atomically loads an aligned 32-bit word from `r`. *)
  val shmLoad32 : shm_region * int -> Word32.word

  (* `shmStore32 (r, off, w)` atomically stores an aligned 32-bit word into `r`. *)
  val shmStore32 : shm_region * int * Word32.word -> unit

  (* `shmBarrier f` issues a full memory barrier across shared-memory mappings. *)
  val shmBarrier : file -> unit

  (* `deleteFile (v, path, syncDir)` removes `path`, optionally syncing its
     parent directory for crash durability. *)
  val deleteFile : vfs * string * bool -> unit

  (* `fileExists (v, path)` is `true` iff `path` exists on `v`. *)
  val fileExists : vfs * string -> bool

  (* `fullPath (v, path)` canonicalizes `path` on `v`. *)
  val fullPath : vfs * string -> string

  (* `randomBytes (v, n)` returns `n` pseudo-random bytes (deterministic on `SimVfs`). *)
  val randomBytes : vfs * int -> Word8Vector.vector

  (* `sleepMicros (v, us)` sleeps for `us` microseconds (advances virtual clock on `SimVfs`). *)
  val sleepMicros : vfs * int -> unit

  (* `lockRank lvl` returns the numeric escalation rank (`0..4`) of `lvl`.

     Example: `SqliteVfs.lockRank SqliteVfs.LockExclusive = 4` *)
  val lockRank : lock_level -> int
end
