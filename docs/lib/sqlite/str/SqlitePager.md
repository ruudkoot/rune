# structure SqlitePager

[SQLite 3 database engine](../README.md) &rsaquo; Databases &rsaquo; [Structures](../structures.md) &rsaquo; **SqlitePager**

|  |  |
| --- | --- |
| Signature | [`SQLITE_PAGER`](../sig/SQLITE_PAGER.md) |
| Status | required |
| Members | 33 |
| Tests | not listed |
| Source | [lib/sqlite/sqlite\_pager.sml](../../../../lib/sqlite/sqlite_pager.sml) |

## Synopsis

```sml
structure SqlitePager : SQLITE_PAGER
```

Transactional page cache, rollback journal, Write-Ahead Log (`WAL`),
binary-compatible `-shm` WAL-index, hot-journal/WAL crash recovery, and
nested savepoints.

## Members

What each means is on [`SQLITE_PAGER`](../sig/SQLITE_PAGER.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`checkpoint_mode`](../sig/SQLITE_PAGER.md#type-checkpoint_mode) | `CheckpointPassive` &#124; `CheckpointFull` &#124; `CheckpointRestart` &#124; `CheckpointTruncate` |
| type | [`checkpoint_result`](../sig/SQLITE_PAGER.md#type-checkpoint_result) | `{busy : bool, checkpointedFrames : int, logFrames : int}` |
| datatype | [`journal_mode`](../sig/SQLITE_PAGER.md#type-journal_mode) | `JournalDelete` &#124; `JournalTruncate` &#124; `JournalPersist` &#124; `JournalMemory` &#124; `JournalWal` &#124; `JournalOff` |
| datatype | [`locking_mode`](../sig/SQLITE_PAGER.md#type-locking_mode) | `LockingNormal` &#124; `LockingExclusive` |
| type | [`page_no`](../sig/SQLITE_PAGER.md#type-page_no) | `Word32.word` |
| type | [`pager`](../sig/SQLITE_PAGER.md#type-pager) | *a type of its own* |
| type | [`pager_config`](../sig/SQLITE_PAGER.md#type-pager_config) | `{busyTimeoutMs : int, cachePages : int, create : bool, journalMode : journal_mode, lockingMode : locking_mode, pageSize : int, path : string, readOnly : bool, synchronous : synchronous, vfs : SqliteVfs.vfs, walAutoCheckpoint : int}` |
| datatype | [`synchronous`](../sig/SQLITE_PAGER.md#type-synchronous) | `SyncOff` &#124; `SyncNormal` &#124; `SyncFull` &#124; `SyncExtra` |
| exception | [`PagerError`](../sig/SQLITE_PAGER.md#exn-pagererror) | `of SqliteVfs.io_error_kind * string` |
| val | [`allocatePage`](../sig/SQLITE_PAGER.md#val-allocatepage) | `pager -> Word32.word` |
| val | [`beginRead`](../sig/SQLITE_PAGER.md#val-beginread) | `pager -> unit` |
| val | [`beginWrite`](../sig/SQLITE_PAGER.md#val-beginwrite) | `pager -> unit` |
| val | [`checkpoint`](../sig/SQLITE_PAGER.md#val-checkpoint) | `pager * checkpoint_mode -> checkpoint_result` |
| val | [`closePager`](../sig/SQLITE_PAGER.md#val-closepager) | `pager -> unit` |
| val | [`commit`](../sig/SQLITE_PAGER.md#val-commit) | `pager -> unit` |
| val | [`dbHeader`](../sig/SQLITE_PAGER.md#val-dbheader) | `pager -> {applicationId : Int32.int, databaseSizePages : Word32.word, defaultCacheSize : Int32.int, fileChangeCounter : Word32.word, firstFreelistTrunk : Word32.word, incrementalVacuum : Word32.word, largestRootPage : Word32.word, leafPayloadFrac : int, maxEmbeddedPayloadFrac : int, minEmbeddedPayloadFrac : int, pageSize : int, readVersion : int, reservedSpace : int, schemaCookie : Word32.word, schemaFormat : Word32.word, sqliteVersionNumber : Word32.word, textEncoding : SqliteValue.text_encoding, totalFreelistPages : Word32.word, userVersion : Int32.int, versionValidFor : Word32.word, writeVersion : int}` |
| val | [`endRead`](../sig/SQLITE_PAGER.md#val-endread) | `pager -> unit` |
| val | [`getPage`](../sig/SQLITE_PAGER.md#val-getpage) | `pager * Word32.word -> Word8Vector.vector` |
| val | [`journalMode`](../sig/SQLITE_PAGER.md#val-journalmode) | `pager -> journal_mode` |
| val | [`openPager`](../sig/SQLITE_PAGER.md#val-openpager) | `pager_config -> pager` |
| val | [`pageCount`](../sig/SQLITE_PAGER.md#val-pagecount) | `pager -> Word32.word` |
| val | [`pageSize`](../sig/SQLITE_PAGER.md#val-pagesize) | `pager -> int` |
| val | [`releaseSavepoint`](../sig/SQLITE_PAGER.md#val-releasesavepoint) | `pager * int -> unit` |
| val | [`rollback`](../sig/SQLITE_PAGER.md#val-rollback) | `pager -> unit` |
| val | [`rollbackToSavepoint`](../sig/SQLITE_PAGER.md#val-rollbacktosavepoint) | `pager * int -> unit` |
| val | [`savepoint`](../sig/SQLITE_PAGER.md#val-savepoint) | `pager -> int` |
| val | [`setCachePages`](../sig/SQLITE_PAGER.md#val-setcachepages) | `pager * int -> unit` |
| val | [`setDbHeader`](../sig/SQLITE_PAGER.md#val-setdbheader) | `pager * {applicationId : Int32.int, databaseSizePages : Word32.word, defaultCacheSize : Int32.int, fileChangeCounter : Word32.word, firstFreelistTrunk : Word32.word, incrementalVacuum : Word32.word, largestRootPage : Word32.word, leafPayloadFrac : int, maxEmbeddedPayloadFrac : int, minEmbeddedPayloadFrac : int, pageSize : int, readVersion : int, reservedSpace : int, schemaCookie : Word32.word, schemaFormat : Word32.word, sqliteVersionNumber : Word32.word, textEncoding : SqliteValue.text_encoding, totalFreelistPages : Word32.word, userVersion : Int32.int, versionValidFor : Word32.word, writeVersion : int} -> unit` |
| val | [`setJournalMode`](../sig/SQLITE_PAGER.md#val-setjournalmode) | `pager * journal_mode -> journal_mode` |
| val | [`setLockingMode`](../sig/SQLITE_PAGER.md#val-setlockingmode) | `pager * locking_mode -> locking_mode` |
| val | [`setSynchronous`](../sig/SQLITE_PAGER.md#val-setsynchronous) | `pager * synchronous -> unit` |
| val | [`truncatePages`](../sig/SQLITE_PAGER.md#val-truncatepages) | `pager * Word32.word -> unit` |
| val | [`writePage`](../sig/SQLITE_PAGER.md#val-writepage) | `pager * Word32.word * Word8Vector.vector -> unit` |

---

<sub>Generated by runedoc from lib/sqlite/sqlite\_pager.sml; do not edit.</sub>
