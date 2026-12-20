# signature SQLITE_VFS

[SQLite 3 database engine](../README.md) &rsaquo; Databases &rsaquo; **SQLITE_VFS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 44 of 44 entries documented |
| Tests | not listed |
| Source | [lib/sqlite/sqlite\_vfs\_sig.sml](../../../../lib/sqlite/sqlite_vfs_sig.sml) |

## Synopsis

```sml
signature SQLITE_VFS
structure SqliteVfs :> SQLITE_VFS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SqliteVfs`](../str/SqliteVfs.md) | Pluggable Virtual File System (`DiskVfs`, `MemVfs`, and Antithesis-style `SimVfs` deterministic crash and fault-injection simulator). | [lib/sqlite/sqlite\_vfs.sml](../../../../lib/sqlite/sqlite_vfs.sml) |

Pluggable Virtual File System (`DiskVfs`, `MemVfs`, and Antithesis-style
`SimVfs` deterministic crash and fault-injection simulator).

Every storage, fsync, byte-range locking, and WAL-index shared-memory
operation in `lib/sqlite` passes through this interface.

## Interface

<pre>
signature SQLITE_VFS =
sig
  datatype <a href="#type-open_flag">open_flag</a> =
      <a href="#con-readonly">ReadOnly</a>
    | <a href="#con-readwrite">ReadWrite</a>
    | <a href="#con-create">Create</a>
    | <a href="#con-exclusive">Exclusive</a>
    | <a href="#con-maindb">MainDb</a>
    | <a href="#con-mainjournal">MainJournal</a>
    | <a href="#con-tempdb">TempDb</a>
    | <a href="#con-wal">Wal</a>
    | <a href="#con-subjournal">Subjournal</a>
  datatype <a href="#type-lock_level">lock_level</a> =
      <a href="#con-locknone">LockNone</a>
    | <a href="#con-lockshared">LockShared</a>
    | <a href="#con-lockreserved">LockReserved</a>
    | <a href="#con-lockpending">LockPending</a>
    | <a href="#con-lockexclusive">LockExclusive</a>
  datatype <a href="#type-sync_mode">sync_mode</a> =
      <a href="#con-syncnormal">SyncNormal</a>
    | <a href="#con-syncfull">SyncFull</a>
    | <a href="#con-syncdataonly">SyncDataOnly</a>
  datatype <a href="#type-shm_lock_op">shm_lock_op</a> =
      <a href="#con-shmlockshared">ShmLockShared</a>
    | <a href="#con-shmlockexclusive">ShmLockExclusive</a>
    | <a href="#con-shmunlockshared">ShmUnlockShared</a>
    | <a href="#con-shmunlockexclusive">ShmUnlockExclusive</a>
  datatype <a href="#type-io_error_kind">io_error_kind</a> =
      <a href="#con-ioread">IoRead</a>
    | <a href="#con-ioshortread">IoShortRead</a>
    | <a href="#con-iowrite">IoWrite</a>
    | <a href="#con-iofsync">IoFsync</a>
    | <a href="#con-iodirfsync">IoDirFsync</a>
    | <a href="#con-iotruncate">IoTruncate</a>
    | <a href="#con-iofstat">IoFstat</a>
    | <a href="#con-iolock">IoLock</a>
    | <a href="#con-iobusy">IoBusy</a>
    | <a href="#con-ionospc">IoNoSpc</a>
    | <a href="#con-ioacces">IoAcces</a>
    | <a href="#con-iocorrupt">IoCorrupt</a>
    | <a href="#con-ioshmmap">IoShmMap</a>
    | <a href="#con-ioshmlock">IoShmLock</a>
    | <a href="#con-ioother">IoOther</a> of string
  exception <a href="#exn-vfserror">VfsError</a> of io_error_kind * string
  type <a href="#type-file">file</a>
  type <a href="#type-shm_region">shm_region</a>
  type <a href="#type-vfs">vfs</a>
  type <a href="#type-sim_config">sim_config</a> =
    {<a href="#fld-sim_config.seed">seed</a> : Word64.word,
     <a href="#fld-sim_config.sectorsize">sectorSize</a> : int,
     <a href="#fld-sim_config.failafterwrites">failAfterWrites</a> : int option,
     <a href="#fld-sim_config.failaftersyncs">failAfterSyncs</a> : int option,
     <a href="#fld-sim_config.ioerrorrateppm">ioErrorRatePpm</a> : int,
     <a href="#fld-sim_config.shortreadrateppm">shortReadRatePpm</a> : int,
     <a href="#fld-sim_config.enospclimitbytes">enospcLimitBytes</a> : Position.int option,
     <a href="#fld-sim_config.tearsectoroncrash">tearSectorOnCrash</a> : bool,
     <a href="#fld-sim_config.reorderunflushed">reorderUnflushed</a> : bool}
  type <a href="#type-sim_stats">sim_stats</a> =
    {<a href="#fld-sim_stats.reads">reads</a> : int,
     <a href="#fld-sim_stats.writes">writes</a> : int,
     <a href="#fld-sim_stats.syncs">syncs</a> : int,
     <a href="#fld-sim_stats.dirsyncs">dirSyncs</a> : int,
     <a href="#fld-sim_stats.truncates">truncates</a> : int,
     <a href="#fld-sim_stats.lockops">lockOps</a> : int,
     <a href="#fld-sim_stats.injectedfaults">injectedFaults</a> : int,
     <a href="#fld-sim_stats.crashes">crashes</a> : int}
  type <a href="#type-sim_env">sim_env</a>
  val <a href="#val-defaultsimconfig">defaultSimConfig</a> : Word64.word -&gt; sim_config
  val <a href="#val-diskvfs">diskVfs</a> : unit -&gt; vfs
  val <a href="#val-memvfs">memVfs</a> : unit -&gt; vfs
  val <a href="#val-simvfs">simVfs</a> : sim_config -&gt; sim_env * vfs
  val <a href="#val-simpowercut">simPowerCut</a> : sim_env -&gt; unit
  val <a href="#val-simstats">simStats</a> : sim_env -&gt; sim_stats
  val <a href="#val-simsetconfig">simSetConfig</a> : sim_env * sim_config -&gt; unit
  val <a href="#val-simsnapshotdisk">simSnapshotDisk</a> : sim_env -&gt; (string * Word8Vector.vector) list
  val <a href="#val-openfile">openFile</a> : vfs * string * open_flag list -&gt; file
  val <a href="#val-closefile">closeFile</a> : file -&gt; unit
  val <a href="#val-readat">readAt</a> : file * Position.int * int -&gt; Word8Vector.vector
  val <a href="#val-writeat">writeAt</a> : file * Position.int * Word8Vector.vector -&gt; unit
  val <a href="#val-truncate">truncate</a> : file * Position.int -&gt; unit
  val <a href="#val-sync">sync</a> : file * sync_mode -&gt; unit
  val <a href="#val-filesize">fileSize</a> : file -&gt; Position.int
  val <a href="#val-lock">lock</a> : file * lock_level -&gt; bool
  val <a href="#val-unlock">unlock</a> : file * lock_level -&gt; unit
  val <a href="#val-checkreservedlock">checkReservedLock</a> : file -&gt; bool
  val <a href="#val-shmmap">shmMap</a> : file * int * int * bool -&gt; shm_region
  val <a href="#val-shmunmap">shmUnmap</a> : file * bool -&gt; unit
  val <a href="#val-shmlock">shmLock</a> : file * int * int * shm_lock_op -&gt; bool
  val <a href="#val-shmread">shmRead</a> : shm_region * int * int -&gt; Word8Vector.vector
  val <a href="#val-shmwrite">shmWrite</a> : shm_region * int * Word8Vector.vector -&gt; unit
  val <a href="#val-shmload32">shmLoad32</a> : shm_region * int -&gt; Word32.word
  val <a href="#val-shmstore32">shmStore32</a> : shm_region * int * Word32.word -&gt; unit
  val <a href="#val-shmbarrier">shmBarrier</a> : file -&gt; unit
  val <a href="#val-deletefile">deleteFile</a> : vfs * string * bool -&gt; unit
  val <a href="#val-fileexists">fileExists</a> : vfs * string -&gt; bool
  val <a href="#val-fullpath">fullPath</a> : vfs * string -&gt; string
  val <a href="#val-randombytes">randomBytes</a> : vfs * int -&gt; Word8Vector.vector
  val <a href="#val-sleepmicros">sleepMicros</a> : vfs * int -&gt; unit
  val <a href="#val-lockrank">lockRank</a> : lock_level -&gt; int
end
</pre>

### <a name="type-open_flag"></a>`open_flag`

```sml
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
```

File open flags matching SQLite VFS semantics.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-readonly"></a>`ReadOnly` |  |  |
| <a name="con-readwrite"></a>`ReadWrite` |  |  |
| <a name="con-create"></a>`Create` |  |  |
| <a name="con-exclusive"></a>`Exclusive` |  |  |
| <a name="con-maindb"></a>`MainDb` |  |  |
| <a name="con-mainjournal"></a>`MainJournal` |  |  |
| <a name="con-tempdb"></a>`TempDb` |  |  |
| <a name="con-wal"></a>`Wal` |  |  |
| <a name="con-subjournal"></a>`Subjournal` |  |  |

### <a name="type-lock_level"></a>`lock_level`

```sml
datatype lock_level =
    LockNone
  | LockShared
  | LockReserved
  | LockPending
  | LockExclusive
```

The five SQLite rollback-journal advisory lock levels.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-locknone"></a>`LockNone` |  |  |
| <a name="con-lockshared"></a>`LockShared` |  |  |
| <a name="con-lockreserved"></a>`LockReserved` |  |  |
| <a name="con-lockpending"></a>`LockPending` |  |  |
| <a name="con-lockexclusive"></a>`LockExclusive` |  |  |

### <a name="type-sync_mode"></a>`sync_mode`

```sml
datatype sync_mode =
    SyncNormal
  | SyncFull
  | SyncDataOnly
```

Durability level requested by [`sync`](#val-sync).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-syncnormal"></a>`SyncNormal` |  |  |
| <a name="con-syncfull"></a>`SyncFull` |  |  |
| <a name="con-syncdataonly"></a>`SyncDataOnly` |  |  |

### <a name="type-shm_lock_op"></a>`shm_lock_op`

```sml
datatype shm_lock_op =
    ShmLockShared
  | ShmLockExclusive
  | ShmUnlockShared
  | ShmUnlockExclusive
```

WAL-index (`-shm`) byte-range lock operations.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-shmlockshared"></a>`ShmLockShared` |  |  |
| <a name="con-shmlockexclusive"></a>`ShmLockExclusive` |  |  |
| <a name="con-shmunlockshared"></a>`ShmUnlockShared` |  |  |
| <a name="con-shmunlockexclusive"></a>`ShmUnlockExclusive` |  |  |

### <a name="type-io_error_kind"></a>`io_error_kind`

```sml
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
```

Structured VFS I/O and locking failure classes.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-ioread"></a>`IoRead` |  |  |
| <a name="con-ioshortread"></a>`IoShortRead` |  |  |
| <a name="con-iowrite"></a>`IoWrite` |  |  |
| <a name="con-iofsync"></a>`IoFsync` |  |  |
| <a name="con-iodirfsync"></a>`IoDirFsync` |  |  |
| <a name="con-iotruncate"></a>`IoTruncate` |  |  |
| <a name="con-iofstat"></a>`IoFstat` |  |  |
| <a name="con-iolock"></a>`IoLock` |  |  |
| <a name="con-iobusy"></a>`IoBusy` |  |  |
| <a name="con-ionospc"></a>`IoNoSpc` |  |  |
| <a name="con-ioacces"></a>`IoAcces` |  |  |
| <a name="con-iocorrupt"></a>`IoCorrupt` |  |  |
| <a name="con-ioshmmap"></a>`IoShmMap` |  |  |
| <a name="con-ioshmlock"></a>`IoShmLock` |  |  |
| <a name="con-ioother"></a>`IoOther` | `string` |  |

### <a name="exn-vfserror"></a>`VfsError`

```sml
exception VfsError of io_error_kind * string
```

Raised by VFS operations on I/O, permission, or space errors.

### <a name="type-file"></a>`file`

```sml
type file
```

An open VFS file handle.

### <a name="type-shm_region"></a>`shm_region`

```sml
type shm_region
```

A mapped shared-memory WAL-index (`-shm`) region.

### <a name="type-vfs"></a>`vfs`

```sml
type vfs
```

A Virtual File System backend instance.

### <a name="type-sim_config"></a>`sim_config`

```sml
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
```

Configuration for deterministic simulation and fault injection (`SimVfs`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sim_config.seed"></a>`seed` | `Word64.word` |  |
| <a name="fld-sim_config.sectorsize"></a>`sectorSize` | `int` |  |
| <a name="fld-sim_config.failafterwrites"></a>`failAfterWrites` | `int option` |  |
| <a name="fld-sim_config.failaftersyncs"></a>`failAfterSyncs` | `int option` |  |
| <a name="fld-sim_config.ioerrorrateppm"></a>`ioErrorRatePpm` | `int` |  |
| <a name="fld-sim_config.shortreadrateppm"></a>`shortReadRatePpm` | `int` |  |
| <a name="fld-sim_config.enospclimitbytes"></a>`enospcLimitBytes` | `Position.int option` |  |
| <a name="fld-sim_config.tearsectoroncrash"></a>`tearSectorOnCrash` | `bool` |  |
| <a name="fld-sim_config.reorderunflushed"></a>`reorderUnflushed` | `bool` |  |

### <a name="type-sim_stats"></a>`sim_stats`

```sml
type sim_stats =
  {reads : int,
   writes : int,
   syncs : int,
   dirSyncs : int,
   truncates : int,
   lockOps : int,
   injectedFaults : int,
   crashes : int}
```

Counters collected by a `SimVfs` simulation environment.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sim_stats.reads"></a>`reads` | `int` |  |
| <a name="fld-sim_stats.writes"></a>`writes` | `int` |  |
| <a name="fld-sim_stats.syncs"></a>`syncs` | `int` |  |
| <a name="fld-sim_stats.dirsyncs"></a>`dirSyncs` | `int` |  |
| <a name="fld-sim_stats.truncates"></a>`truncates` | `int` |  |
| <a name="fld-sim_stats.lockops"></a>`lockOps` | `int` |  |
| <a name="fld-sim_stats.injectedfaults"></a>`injectedFaults` | `int` |  |
| <a name="fld-sim_stats.crashes"></a>`crashes` | `int` |  |

### <a name="type-sim_env"></a>`sim_env`

```sml
type sim_env
```

Controller handle for inspecting and crashing a simulated disk environment.

### <a name="val-defaultsimconfig"></a>`defaultSimConfig`

```sml
val defaultSimConfig : Word64.word -> sim_config
```

`defaultSimConfig seed` is a clean `SimVfs` config with 512-byte sectors,
zero fault rates, torn sectors enabled on crash, and volatile write reordering.

**Example** `#sectorSize (SqliteVfs.defaultSimConfig 0w1) = 512`

### <a name="val-diskvfs"></a>`diskVfs`

```sml
val diskVfs : unit -> vfs
```

`diskVfs ()` is the production OS filesystem VFS backed by [`Posix`](../../basis/str/Posix.md) and [`Shm`](../../basis/str/Shm.md)
with a process-local `(dev, ino)` lock table.

### <a name="val-memvfs"></a>`memVfs`

```sml
val memVfs : unit -> vfs
```

`memVfs ()` is a pure in-memory VFS with shared-memory and advisory lock
emulation for `:memory:` and named in-memory databases.

### <a name="val-simvfs"></a>`simVfs`

```sml
val simVfs : sim_config -> sim_env * vfs
```

`simVfs cfg` constructs a deterministic simulated filesystem separating
volatile page cache from durable disk sectors.

### <a name="val-simpowercut"></a>`simPowerCut`

```sml
val simPowerCut : sim_env -> unit
```

`simPowerCut env` simulates instantaneous power loss on `env`.

Drops all un-fsynced writes and directory mutations (with optional torn
512-byte sectors) and forcibly invalidates all open handles and locks.

### <a name="val-simstats"></a>`simStats`

```sml
val simStats : sim_env -> sim_stats
```

`simStats env` returns the operation and injected-fault counters of `env`.

### <a name="val-simsetconfig"></a>`simSetConfig`

```sml
val simSetConfig : sim_env * sim_config -> unit
```

`simSetConfig (env, cfg)` updates fault-injection parameters on `env`.

### <a name="val-simsnapshotdisk"></a>`simSnapshotDisk`

```sml
val simSnapshotDisk : sim_env -> (string * Word8Vector.vector) list
```

`simSnapshotDisk env` returns every durable file on the simulated disk as
`(path, bytes)` for inspection or cross-checking with C SQLite 3.

### <a name="val-openfile"></a>`openFile`

```sml
val openFile : vfs * string * open_flag list -> file
```

`openFile (v, path, flags)` opens or creates `path` on VFS `v`.

Raises [`VfsError`](#exn-vfserror) on failure.

### <a name="val-closefile"></a>`closeFile`

```sml
val closeFile : file -> unit
```

`closeFile f` closes `f` and releases its locks safely without dropping
locks held by sibling descriptors on the same inode.

### <a name="val-readat"></a>`readAt`

```sml
val readAt : file * Position.int * int -> Word8Vector.vector
```

`readAt (f, offset, len)` reads up to `len` bytes starting at `offset`.

Zero-fills short reads past EOF per SQLite VFS semantics or raises
`VfsError (IoShortRead, ...)` when configured.

### <a name="val-writeat"></a>`writeAt`

```sml
val writeAt : file * Position.int * Word8Vector.vector -> unit
```

`writeAt (f, offset, bytes)` writes all bytes at `offset`.

Raises [`VfsError`](#exn-vfserror) on short write, `ENOSPC`, or I/O error.

### <a name="val-truncate"></a>`truncate`

```sml
val truncate : file * Position.int -> unit
```

`truncate (f, size)` sets the length of `f` to `size` bytes.

### <a name="val-sync"></a>`sync`

```sml
val sync : file * sync_mode -> unit
```

`sync (f, mode)` flushes file data to durable storage.

### <a name="val-filesize"></a>`fileSize`

```sml
val fileSize : file -> Position.int
```

`fileSize f` returns the current byte length of `f`.

### <a name="val-lock"></a>`lock`

```sml
val lock : file * lock_level -> bool
```

`lock (f, level)` attempts to upgrade `f`'s advisory lock to `level`,
returning `false` if another connection holds a conflicting lock.

### <a name="val-unlock"></a>`unlock`

```sml
val unlock : file * lock_level -> unit
```

`unlock (f, level)` downgrades `f`'s advisory lock to `level`.

### <a name="val-checkreservedlock"></a>`checkReservedLock`

```sml
val checkReservedLock : file -> bool
```

`checkReservedLock f` is `true` if any connection holds a [`LockReserved`](#con-lockreserved)
or stronger lock on `f`.

### <a name="val-shmmap"></a>`shmMap`

```sml
val shmMap : file * int * int * bool -> shm_region
```

`shmMap (f, regionIdx, regionSize, extend)` maps 32 KiB `-shm` region
`regionIdx` associated with database file `f`.

### <a name="val-shmunmap"></a>`shmUnmap`

```sml
val shmUnmap : file * bool -> unit
```

`shmUnmap (f, deleteFlag)` unmaps all `-shm` regions of `f`, unlinking
the `-shm` file when `deleteFlag` is `true`.

### <a name="val-shmlock"></a>`shmLock`

```sml
val shmLock : file * int * int * shm_lock_op -> bool
```

`shmLock (f, offset, count, lockOp)` acquires or releases `count` WAL-index
lock slots starting at `offset` (`0..7`), returning `false` if busy.

### <a name="val-shmread"></a>`shmRead`

```sml
val shmRead : shm_region * int * int -> Word8Vector.vector
```

`shmRead (r, off, len)` copies `len` bytes from `-shm` region `r` at `off`.

### <a name="val-shmwrite"></a>`shmWrite`

```sml
val shmWrite : shm_region * int * Word8Vector.vector -> unit
```

`shmWrite (r, off, bytes)` writes `bytes` into `-shm` region `r` at `off`.

### <a name="val-shmload32"></a>`shmLoad32`

```sml
val shmLoad32 : shm_region * int -> Word32.word
```

`shmLoad32 (r, off)` atomically loads an aligned 32-bit word from `r`.

### <a name="val-shmstore32"></a>`shmStore32`

```sml
val shmStore32 : shm_region * int * Word32.word -> unit
```

`shmStore32 (r, off, w)` atomically stores an aligned 32-bit word into `r`.

### <a name="val-shmbarrier"></a>`shmBarrier`

```sml
val shmBarrier : file -> unit
```

`shmBarrier f` issues a full memory barrier across shared-memory mappings.

### <a name="val-deletefile"></a>`deleteFile`

```sml
val deleteFile : vfs * string * bool -> unit
```

`deleteFile (v, path, syncDir)` removes `path`, optionally syncing its
parent directory for crash durability.

### <a name="val-fileexists"></a>`fileExists`

```sml
val fileExists : vfs * string -> bool
```

`fileExists (v, path)` is `true` iff `path` exists on `v`.

### <a name="val-fullpath"></a>`fullPath`

```sml
val fullPath : vfs * string -> string
```

`fullPath (v, path)` canonicalizes `path` on `v`.

### <a name="val-randombytes"></a>`randomBytes`

```sml
val randomBytes : vfs * int -> Word8Vector.vector
```

`randomBytes (v, n)` returns `n` pseudo-random bytes (deterministic on `SimVfs`).

### <a name="val-sleepmicros"></a>`sleepMicros`

```sml
val sleepMicros : vfs * int -> unit
```

`sleepMicros (v, us)` sleeps for `us` microseconds (advances virtual clock on `SimVfs`).

### <a name="val-lockrank"></a>`lockRank`

```sml
val lockRank : lock_level -> int
```

`lockRank lvl` returns the numeric escalation rank (`0..4`) of `lvl`.

**Example** `SqliteVfs.lockRank SqliteVfs.LockExclusive = 4`

---

<sub>Generated by runedoc from lib/sqlite/sqlite\_vfs\_sig.sml; do not edit.</sub>
