(* file: lib/sqlite/sqlite_vfs_types.sml *)
(* Internal shared VFS datatypes, exception, and lock-level ranking helper
   shared across `SqliteVfsDisk`, `SqliteVfsMem`, `SqliteVfsSim`, and `SqliteVfs`. *)
structure SqliteVfsTypes =
struct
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

  datatype lock_level =
      LockNone
    | LockShared
    | LockReserved
    | LockPending
    | LockExclusive

  datatype sync_mode =
      SyncNormal
    | SyncFull
    | SyncDataOnly

  datatype shm_lock_op =
      ShmLockShared
    | ShmLockExclusive
    | ShmUnlockShared
    | ShmUnlockExclusive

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

  exception VfsError of io_error_kind * string

  fun lockRank (l : lock_level) : int =
    case l of
      LockNone => 0
    | LockShared => 1
    | LockReserved => 2
    | LockPending => 3
    | LockExclusive => 4
end
