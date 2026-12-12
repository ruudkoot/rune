# signature SQLITE_PAGER

[SQLite 3 database engine](../README.md) &rsaquo; Databases &rsaquo; **SQLITE_PAGER**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 33 of 33 entries documented |
| Tests | not listed |
| Source | [lib/sqlite/sqlite\_pager\_sig.sml](../../../../lib/sqlite/sqlite_pager_sig.sml) |

## Synopsis

```sml
signature SQLITE_PAGER
structure SqlitePager : SQLITE_PAGER
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SqlitePager`](../str/SqlitePager.md) | Transactional page cache, rollback journal, Write-Ahead Log (`WAL`), binary-compatible `-shm` WAL-index, hot-journal/WAL crash recovery, and nested savepoints. | [lib/sqlite/sqlite\_pager.sml](../../../../lib/sqlite/sqlite_pager.sml) |

Transactional page cache, rollback journal, Write-Ahead Log (`WAL`),
binary-compatible `-shm` WAL-index, hot-journal/WAL crash recovery, and
nested savepoints.

## Interface

<pre>
signature SQLITE_PAGER =
sig
  type <a href="#type-page_no">page_no</a> = Word32.word
  datatype <a href="#type-journal_mode">journal_mode</a> =
      <a href="#con-journaldelete">JournalDelete</a>
    | <a href="#con-journaltruncate">JournalTruncate</a>
    | <a href="#con-journalpersist">JournalPersist</a>
    | <a href="#con-journalmemory">JournalMemory</a>
    | <a href="#con-journalwal">JournalWal</a>
    | <a href="#con-journaloff">JournalOff</a>
  datatype <a href="#type-synchronous">synchronous</a> =
      <a href="#con-syncoff">SyncOff</a>
    | <a href="#con-syncnormal">SyncNormal</a>
    | <a href="#con-syncfull">SyncFull</a>
    | <a href="#con-syncextra">SyncExtra</a>
  datatype <a href="#type-locking_mode">locking_mode</a> =
      <a href="#con-lockingnormal">LockingNormal</a>
    | <a href="#con-lockingexclusive">LockingExclusive</a>
  datatype <a href="#type-checkpoint_mode">checkpoint_mode</a> =
      <a href="#con-checkpointpassive">CheckpointPassive</a>
    | <a href="#con-checkpointfull">CheckpointFull</a>
    | <a href="#con-checkpointrestart">CheckpointRestart</a>
    | <a href="#con-checkpointtruncate">CheckpointTruncate</a>
  type <a href="#type-checkpoint_result">checkpoint_result</a> =
    {<a href="#fld-checkpoint_result.busy">busy</a> : bool,
     <a href="#fld-checkpoint_result.logframes">logFrames</a> : int,
     <a href="#fld-checkpoint_result.checkpointedframes">checkpointedFrames</a> : int}
  type <a href="#type-pager_config">pager_config</a> =
    {<a href="#fld-pager_config.vfs">vfs</a> : SqliteVfs.vfs,
     <a href="#fld-pager_config.path">path</a> : string,
     <a href="#fld-pager_config.readonly">readOnly</a> : bool,
     <a href="#fld-pager_config.create">create</a> : bool,
     <a href="#fld-pager_config.pagesize">pageSize</a> : int,
     <a href="#fld-pager_config.cachepages">cachePages</a> : int,
     <a href="#fld-pager_config.journalmode">journalMode</a> : journal_mode,
     <a href="#fld-pager_config.synchronous">synchronous</a> : synchronous,
     <a href="#fld-pager_config.lockingmode">lockingMode</a> : locking_mode,
     <a href="#fld-pager_config.walautocheckpoint">walAutoCheckpoint</a> : int,
     <a href="#fld-pager_config.busytimeoutms">busyTimeoutMs</a> : int}
  type <a href="#type-pager">pager</a>
  exception <a href="#exn-pagererror">PagerError</a> of SqliteVfs.io_error_kind * string
  val <a href="#val-openpager">openPager</a> : pager_config -&gt; pager
  val <a href="#val-closepager">closePager</a> : pager -&gt; unit
  val <a href="#val-pagesize">pageSize</a> : pager -&gt; int
  val <a href="#val-pagecount">pageCount</a> : pager -&gt; Word32.word
  val <a href="#val-journalmode">journalMode</a> : pager -&gt; journal_mode
  val <a href="#val-setjournalmode">setJournalMode</a> : pager * journal_mode -&gt; journal_mode
  val <a href="#val-setsynchronous">setSynchronous</a> : pager * synchronous -&gt; unit
  val <a href="#val-setcachepages">setCachePages</a> : pager * int -&gt; unit
  val <a href="#val-setlockingmode">setLockingMode</a> : pager * locking_mode -&gt; locking_mode
  val <a href="#val-beginread">beginRead</a> : pager -&gt; unit
  val <a href="#val-beginwrite">beginWrite</a> : pager -&gt; unit
  val <a href="#val-commit">commit</a> : pager -&gt; unit
  val <a href="#val-rollback">rollback</a> : pager -&gt; unit
  val <a href="#val-endread">endRead</a> : pager -&gt; unit
  val <a href="#val-savepoint">savepoint</a> : pager -&gt; int
  val <a href="#val-releasesavepoint">releaseSavepoint</a> : pager * int -&gt; unit
  val <a href="#val-rollbacktosavepoint">rollbackToSavepoint</a> : pager * int -&gt; unit
  val <a href="#val-getpage">getPage</a> : pager * page_no -&gt; Word8Vector.vector
  val <a href="#val-writepage">writePage</a> : pager * page_no * Word8Vector.vector -&gt; unit
  val <a href="#val-allocatepage">allocatePage</a> : pager -&gt; page_no
  val <a href="#val-truncatepages">truncatePages</a> : pager * Word32.word -&gt; unit
  val <a href="#val-checkpoint">checkpoint</a> : pager * checkpoint_mode -&gt; checkpoint_result
  val <a href="#val-dbheader">dbHeader</a> : pager -&gt; SqliteFormat.db_header
  val <a href="#val-setdbheader">setDbHeader</a> : pager * SqliteFormat.db_header -&gt; unit
end
</pre>

### <a name="type-page_no"></a>`page_no`

```sml
type page_no = Word32.word
```

1-based SQLite page number (`1` is Page 1 carrying the 100-byte header).

### <a name="type-journal_mode"></a>`journal_mode`

```sml
datatype journal_mode =
    JournalDelete
  | JournalTruncate
  | JournalPersist
  | JournalMemory
  | JournalWal
  | JournalOff
```

Supported SQLite journal modes.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-journaldelete"></a>`JournalDelete` |  |  |
| <a name="con-journaltruncate"></a>`JournalTruncate` |  |  |
| <a name="con-journalpersist"></a>`JournalPersist` |  |  |
| <a name="con-journalmemory"></a>`JournalMemory` |  |  |
| <a name="con-journalwal"></a>`JournalWal` |  |  |
| <a name="con-journaloff"></a>`JournalOff` |  |  |

### <a name="type-synchronous"></a>`synchronous`

```sml
datatype synchronous =
    SyncOff
  | SyncNormal
  | SyncFull
  | SyncExtra
```

Durability fsync policy (`PRAGMA synchronous`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-syncoff"></a>`SyncOff` |  |  |
| <a name="con-syncnormal"></a>`SyncNormal` |  |  |
| <a name="con-syncfull"></a>`SyncFull` |  |  |
| <a name="con-syncextra"></a>`SyncExtra` |  |  |

### <a name="type-locking_mode"></a>`locking_mode`

```sml
datatype locking_mode =
    LockingNormal
  | LockingExclusive
```

Connection locking mode (`PRAGMA locking_mode`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-lockingnormal"></a>`LockingNormal` |  |  |
| <a name="con-lockingexclusive"></a>`LockingExclusive` |  |  |

### <a name="type-checkpoint_mode"></a>`checkpoint_mode`

```sml
datatype checkpoint_mode =
    CheckpointPassive
  | CheckpointFull
  | CheckpointRestart
  | CheckpointTruncate
```

WAL checkpoint aggressiveness (`PRAGMA wal_checkpoint(...)`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-checkpointpassive"></a>`CheckpointPassive` |  |  |
| <a name="con-checkpointfull"></a>`CheckpointFull` |  |  |
| <a name="con-checkpointrestart"></a>`CheckpointRestart` |  |  |
| <a name="con-checkpointtruncate"></a>`CheckpointTruncate` |  |  |

### <a name="type-checkpoint_result"></a>`checkpoint_result`

```sml
type checkpoint_result =
  {busy : bool,
   logFrames : int,
   checkpointedFrames : int}
```

Outcome reported by [`checkpoint`](#val-checkpoint).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-checkpoint_result.busy"></a>`busy` | `bool` |  |
| <a name="fld-checkpoint_result.logframes"></a>`logFrames` | `int` |  |
| <a name="fld-checkpoint_result.checkpointedframes"></a>`checkpointedFrames` | `int` |  |

### <a name="type-pager_config"></a>`pager_config`

```sml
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
```

Configuration for opening a pager instance.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pager_config.vfs"></a>`vfs` | `SqliteVfs.vfs` |  |
| <a name="fld-pager_config.path"></a>`path` | `string` |  |
| <a name="fld-pager_config.readonly"></a>`readOnly` | `bool` |  |
| <a name="fld-pager_config.create"></a>`create` | `bool` |  |
| <a name="fld-pager_config.pagesize"></a>`pageSize` | `int` |  |
| <a name="fld-pager_config.cachepages"></a>`cachePages` | `int` |  |
| <a name="fld-pager_config.journalmode"></a>`journalMode` | `journal_mode` |  |
| <a name="fld-pager_config.synchronous"></a>`synchronous` | `synchronous` |  |
| <a name="fld-pager_config.lockingmode"></a>`lockingMode` | `locking_mode` |  |
| <a name="fld-pager_config.walautocheckpoint"></a>`walAutoCheckpoint` | `int` |  |
| <a name="fld-pager_config.busytimeoutms"></a>`busyTimeoutMs` | `int` |  |

### <a name="type-pager"></a>`pager`

```sml
type pager
```

An open transactional pager handle.

### <a name="exn-pagererror"></a>`PagerError`

```sml
exception PagerError of SqliteVfs.io_error_kind * string
```

Raised on pager I/O, locking, or corruption errors.

### <a name="val-openpager"></a>`openPager`

```sml
val openPager : pager_config -> pager
```

`openPager cfg` opens the database file on `#vfs cfg` (detecting existing
page size, WAL mode, and any hot journal).

### <a name="val-closepager"></a>`closePager`

```sml
val closePager : pager -> unit
```

`closePager p` rolls back any active transaction, checkpoints if exclusive
or last WAL connection, and closes all file and `-shm` handles.

### <a name="val-pagesize"></a>`pageSize`

```sml
val pageSize : pager -> int
```

`pageSize p` is the database page size in bytes (`512..65536`).

### <a name="val-pagecount"></a>`pageCount`

```sml
val pageCount : pager -> Word32.word
```

`pageCount p` is the logical database size in pages for the current snapshot.

### <a name="val-journalmode"></a>`journalMode`

```sml
val journalMode : pager -> journal_mode
```

`journalMode p` is the active journal mode of `p`.

### <a name="val-setjournalmode"></a>`setJournalMode`

```sml
val setJournalMode : pager * journal_mode -> journal_mode
```

`setJournalMode (p, mode)` switches `p` to `mode` (updating header
versions `1 <-> 2` when entering/leaving WAL) and returns the active mode.

### <a name="val-setsynchronous"></a>`setSynchronous`

```sml
val setSynchronous : pager * synchronous -> unit
```

`setSynchronous (p, s)` updates the fsync durability policy of `p`.

### <a name="val-setcachepages"></a>`setCachePages`

```sml
val setCachePages : pager * int -> unit
```

`setCachePages (p, n)` bounds the LRU page cache to at most `n` clean pages.

### <a name="val-setlockingmode"></a>`setLockingMode`

```sml
val setLockingMode : pager * locking_mode -> locking_mode
```

`setLockingMode (p, m)` sets [`LockingNormal`](#con-lockingnormal) or [`LockingExclusive`](#con-lockingexclusive).

### <a name="val-beginread"></a>`beginRead`

```sml
val beginRead : pager -> unit
```

`beginRead p` acquires a consistent read snapshot (SHARED lock or WAL
read mark, recovering any hot journal or unindexed WAL frames first).

### <a name="val-beginwrite"></a>`beginWrite`

```sml
val beginWrite : pager -> unit
```

`beginWrite p` acquires a write transaction (RESERVED/EXCLUSIVE or
`WAL_WRITE_LOCK`).

### <a name="val-commit"></a>`commit`

```sml
val commit : pager -> unit
```

`commit p` atomically commits all dirty pages via the active journal or WAL.

### <a name="val-rollback"></a>`rollback`

```sml
val rollback : pager -> unit
```

`rollback p` discards dirty pages and restores pre-transaction state.

### <a name="val-endread"></a>`endRead`

```sml
val endRead : pager -> unit
```

`endRead p` releases the active read snapshot when no write is open.

### <a name="val-savepoint"></a>`savepoint`

```sml
val savepoint : pager -> int
```

`savepoint p` opens a nested statement/savepoint journal and returns its
savepoint id.

### <a name="val-releasesavepoint"></a>`releaseSavepoint`

```sml
val releaseSavepoint : pager * int -> unit
```

`releaseSavepoint (p, id)` merges savepoint `id` (and nested children)
into its parent transaction.

### <a name="val-rollbacktosavepoint"></a>`rollbackToSavepoint`

```sml
val rollbackToSavepoint : pager * int -> unit
```

`rollbackToSavepoint (p, id)` restores pages modified since `id` while
keeping savepoint `id` active.

### <a name="val-getpage"></a>`getPage`

```sml
val getPage : pager * page_no -> Word8Vector.vector
```

`getPage (p, pgno)` reads page `pgno` from cache, WAL, or database file.

### <a name="val-writepage"></a>`writePage`

```sml
val writePage : pager * page_no * Word8Vector.vector -> unit
```

`writePage (p, pgno, bytes)` journals the original page (in rollback mode)
and marks `pgno` dirty with `bytes` (length must equal `pageSize p`).

### <a name="val-allocatepage"></a>`allocatePage`

```sml
val allocatePage : pager -> page_no
```

`allocatePage p` extends the database by one page and returns its number,
skipping the 1 GiB lock-byte page automatically.

### <a name="val-truncatepages"></a>`truncatePages`

```sml
val truncatePages : pager * Word32.word -> unit
```

`truncatePages (p, n)` shrinks the logical database size to `n` pages.

### <a name="val-checkpoint"></a>`checkpoint`

```sml
val checkpoint : pager * checkpoint_mode -> checkpoint_result
```

`checkpoint (p, mode)` transfers committed WAL frames back into the main
database file according to `mode`.

### <a name="val-dbheader"></a>`dbHeader`

```sml
val dbHeader : pager -> SqliteFormat.db_header
```

`dbHeader p` returns the decoded 100-byte database header of Page 1.

### <a name="val-setdbheader"></a>`setDbHeader`

```sml
val setDbHeader : pager * SqliteFormat.db_header -> unit
```

`setDbHeader (p, hdr)` updates the 100-byte database header on Page 1.

---

<sub>Generated by runedoc from lib/sqlite/sqlite\_pager\_sig.sml; do not edit.</sub>
