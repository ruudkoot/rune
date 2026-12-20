# structure SqliteVfs

[SQLite 3 database engine](../README.md) &rsaquo; Databases &rsaquo; [Structures](../structures.md) &rsaquo; **SqliteVfs**

|  |  |
| --- | --- |
| Signature | [`SQLITE_VFS`](../sig/SQLITE_VFS.md) |
| Status | required |
| Members | 44 |
| Tests | not listed |
| Source | [lib/sqlite/sqlite\_vfs.sml](../../../../lib/sqlite/sqlite_vfs.sml) |

## Synopsis

```sml
structure SqliteVfs :> SQLITE_VFS
```

Pluggable Virtual File System (`DiskVfs`, `MemVfs`, and Antithesis-style
`SimVfs` deterministic crash and fault-injection simulator).

## Members

What each means is on [`SQLITE_VFS`](../sig/SQLITE_VFS.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`file`](../sig/SQLITE_VFS.md#type-file) | *a type of its own* |
| datatype | [`io_error_kind`](../sig/SQLITE_VFS.md#type-io_error_kind) | `IoRead` &#124; `IoShortRead` &#124; `IoWrite` &#124; `IoFsync` &#124; `IoDirFsync` &#124; `IoTruncate` &#124; `IoFstat` &#124; `IoLock` &#124; `IoBusy` &#124; `IoNoSpc` &#124; `IoAcces` &#124; `IoCorrupt` &#124; `IoShmMap` &#124; `IoShmLock` &#124; `IoOther` |
| datatype | [`lock_level`](../sig/SQLITE_VFS.md#type-lock_level) | `LockNone` &#124; `LockShared` &#124; `LockReserved` &#124; `LockPending` &#124; `LockExclusive` |
| datatype | [`open_flag`](../sig/SQLITE_VFS.md#type-open_flag) | `ReadOnly` &#124; `ReadWrite` &#124; `Create` &#124; `Exclusive` &#124; `MainDb` &#124; `MainJournal` &#124; `TempDb` &#124; `Wal` &#124; `Subjournal` |
| datatype | [`shm_lock_op`](../sig/SQLITE_VFS.md#type-shm_lock_op) | `ShmLockShared` &#124; `ShmLockExclusive` &#124; `ShmUnlockShared` &#124; `ShmUnlockExclusive` |
| type | [`shm_region`](../sig/SQLITE_VFS.md#type-shm_region) | *a type of its own* |
| type | [`sim_config`](../sig/SQLITE_VFS.md#type-sim_config) | `{enospcLimitBytes : Position.int option, failAfterSyncs : int option, failAfterWrites : int option, ioErrorRatePpm : int, reorderUnflushed : bool, sectorSize : int, seed : Word64.word, shortReadRatePpm : int, tearSectorOnCrash : bool}` |
| type | [`sim_env`](../sig/SQLITE_VFS.md#type-sim_env) | *a type of its own* |
| type | [`sim_stats`](../sig/SQLITE_VFS.md#type-sim_stats) | `{crashes : int, dirSyncs : int, injectedFaults : int, lockOps : int, reads : int, syncs : int, truncates : int, writes : int}` |
| datatype | [`sync_mode`](../sig/SQLITE_VFS.md#type-sync_mode) | `SyncNormal` &#124; `SyncFull` &#124; `SyncDataOnly` |
| type | [`vfs`](../sig/SQLITE_VFS.md#type-vfs) | *a type of its own* |
| exception | [`VfsError`](../sig/SQLITE_VFS.md#exn-vfserror) | `of io_error_kind * string` |
| val | [`checkReservedLock`](../sig/SQLITE_VFS.md#val-checkreservedlock) | `file -> bool` |
| val | [`closeFile`](../sig/SQLITE_VFS.md#val-closefile) | `file -> unit` |
| val | [`defaultSimConfig`](../sig/SQLITE_VFS.md#val-defaultsimconfig) | `Word64.word -> sim_config` |
| val | [`deleteFile`](../sig/SQLITE_VFS.md#val-deletefile) | `vfs * string * bool -> unit` |
| val | [`diskVfs`](../sig/SQLITE_VFS.md#val-diskvfs) | `unit -> vfs` |
| val | [`fileExists`](../sig/SQLITE_VFS.md#val-fileexists) | `vfs * string -> bool` |
| val | [`fileSize`](../sig/SQLITE_VFS.md#val-filesize) | `file -> Position.int` |
| val | [`fullPath`](../sig/SQLITE_VFS.md#val-fullpath) | `vfs * string -> string` |
| val | [`lock`](../sig/SQLITE_VFS.md#val-lock) | `file * lock_level -> bool` |
| val | [`lockRank`](../sig/SQLITE_VFS.md#val-lockrank) | `lock_level -> int` |
| val | [`memVfs`](../sig/SQLITE_VFS.md#val-memvfs) | `unit -> vfs` |
| val | [`openFile`](../sig/SQLITE_VFS.md#val-openfile) | `vfs * string * open_flag list -> file` |
| val | [`randomBytes`](../sig/SQLITE_VFS.md#val-randombytes) | `vfs * int -> Word8Vector.vector` |
| val | [`readAt`](../sig/SQLITE_VFS.md#val-readat) | `file * Position.int * int -> Word8Vector.vector` |
| val | [`shmBarrier`](../sig/SQLITE_VFS.md#val-shmbarrier) | `file -> unit` |
| val | [`shmLoad32`](../sig/SQLITE_VFS.md#val-shmload32) | `shm_region * int -> Word32.word` |
| val | [`shmLock`](../sig/SQLITE_VFS.md#val-shmlock) | `file * int * int * shm_lock_op -> bool` |
| val | [`shmMap`](../sig/SQLITE_VFS.md#val-shmmap) | `file * int * int * bool -> shm_region` |
| val | [`shmRead`](../sig/SQLITE_VFS.md#val-shmread) | `shm_region * int * int -> Word8Vector.vector` |
| val | [`shmStore32`](../sig/SQLITE_VFS.md#val-shmstore32) | `shm_region * int * Word32.word -> unit` |
| val | [`shmUnmap`](../sig/SQLITE_VFS.md#val-shmunmap) | `file * bool -> unit` |
| val | [`shmWrite`](../sig/SQLITE_VFS.md#val-shmwrite) | `shm_region * int * Word8Vector.vector -> unit` |
| val | [`simPowerCut`](../sig/SQLITE_VFS.md#val-simpowercut) | `sim_env -> unit` |
| val | [`simSetConfig`](../sig/SQLITE_VFS.md#val-simsetconfig) | `sim_env * sim_config -> unit` |
| val | [`simSnapshotDisk`](../sig/SQLITE_VFS.md#val-simsnapshotdisk) | `sim_env -> (string * Word8Vector.vector) list` |
| val | [`simStats`](../sig/SQLITE_VFS.md#val-simstats) | `sim_env -> sim_stats` |
| val | [`simVfs`](../sig/SQLITE_VFS.md#val-simvfs) | `sim_config -> sim_env * vfs` |
| val | [`sleepMicros`](../sig/SQLITE_VFS.md#val-sleepmicros) | `vfs * int -> unit` |
| val | [`sync`](../sig/SQLITE_VFS.md#val-sync) | `file * sync_mode -> unit` |
| val | [`truncate`](../sig/SQLITE_VFS.md#val-truncate) | `file * Position.int -> unit` |
| val | [`unlock`](../sig/SQLITE_VFS.md#val-unlock) | `file * lock_level -> unit` |
| val | [`writeAt`](../sig/SQLITE_VFS.md#val-writeat) | `file * Position.int * Word8Vector.vector -> unit` |

---

<sub>Generated by runedoc from lib/sqlite/sqlite\_vfs.sml; do not edit.</sub>
