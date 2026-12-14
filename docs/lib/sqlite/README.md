# SQLite 3 database engine

Pure native Standard ML SQLite 3 relational database engine with byte-exact
on-disk, Rollback Journal, and cross-process WAL/SHM compatibility, built over
`lib/collections`, `lib/binary`, `lib/unicode`, `lib/encoding`, `lib/json`,
`lib/calendar`, `lib/random`, `lib/pretty`, `lib/regex`, and `Shm`, with zero
dependency on C `libsqlite3`.

Provides [`SqliteValue`](str/SqliteValue.md) for dynamic SQLite 3 storage classes, affinities, exact
`Int64`\-vs-`real` ordering, and `BINARY`/`NOCASE`/`RTRIM` collations;
[`SqliteFormat`](str/SqliteFormat.md) for 100-byte database headers, 1-to-9-byte varints, record
serial codecs in UTF-8/UTF-16le/UTF-16be, and journal/WAL/`-shm` codecs;
[`SqliteVfs`](str/SqliteVfs.md) (`DiskVfs`, `MemVfs`, and deterministic fault-injection `SimVfs`);
[`SqlitePager`](str/SqlitePager.md) for bounded LRU page caching, 5-state POSIX locking, rollback
journals, savepoint statement journals, and live multi-process WAL + `-shm`;
[`SqliteBtree`](str/SqliteBtree.md) for table/index B-trees, `WITHOUT ROWID`, overflow chains,
`auto_vacuum` pointer maps, `VACUUM`, and `PRAGMA integrity_check`; [`SqliteSql`](str/SqliteSql.md)
for SQLite 3.45 lexing, parsing, and `Pretty` formatting; [`SqliteSchema`](str/SqliteSchema.md) for
`sqlite_schema` catalog inspection; [`SqliteVtab`](str/SqliteVtab.md), [`SqliteFts5`](str/SqliteFts5.md) (BM25,
`highlight`, `snippet`, binary-compatible shadow tables), and [`SqliteRtree`](str/SqliteRtree.md)
(1D-5D `rtree`/`rtree_i32` with binary-compatible shadow tables); [`SqlitePlan`](str/SqlitePlan.md)
for cost-based planning (`ANALYZE`/`sqlite_stat1`, `EXPLAIN QUERY PLAN`) and
Volcano pull-cursor execution; [`SqliteBackup`](str/SqliteBackup.md) for stepped online backups; and
the idiomatic [`Sqlite`](str/Sqlite.md) application facade (`withDb`, `withStmt`,
`withTransaction`, `withSavepoint`, typed row decoders, scalar/aggregate/window
UDFs, custom collations, authorizer, hooks, and resource limits). Rune-only per
`docs/plans/lib/sqlite.md` D9.

[How to read these pages](../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md) &middot; index: [a](index/a.md) [b](index/b.md) [c](index/c.md) [d](index/d.md) [e](index/e.md) [f](index/f.md) [g](index/g.md) [h](index/h.md) [i](index/i.md) [j](index/j.md) [k](index/k.md) [l](index/l.md) [m](index/m.md) [n](index/n.md) [o](index/o.md) [p](index/p.md) [q](index/q.md) [r](index/r.md) [s](index/s.md) [t](index/t.md) [u](index/u.md) [v](index/v.md) [w](index/w.md)

## Databases

| Signature |  |
| --- | --- |
| [`SQLITE`](sig/SQLITE.md) | Idiomatic Standard ML '97 SQLite 3 database engine API: connections, prepared statements, typed row decoders, exception-safe transactions and savepoints, UDFs, collations, virtual tables, authorizer, hooks, and backup. |
| [`SQLITE_BACKUP`](sig/SQLITE_BACKUP.md) | Stepped online SQLite 3 database backup API (`sqlite3_backup_*` equivalent), copying pages atomically while tolerating concurrent writes to the source. |
| [`SQLITE_BTREE`](sig/SQLITE_BTREE.md) | SQLite 3 B-tree storage engine supporting table and index B-trees, `WITHOUT ROWID` tables, overflow chains, freelist and `auto_vacuum` pointer-map pages, `VACUUM`, and `PRAGMA integrity_check`. |
| [`SQLITE_FORMAT`](sig/SQLITE_FORMAT.md) | Binary codecs for the SQLite 3 database file format, Huffman-free big-endian varints, record payloads, B-tree page headers, rollback journals, WAL frames, and `-shm` WAL-index headers. |
| [`SQLITE_FTS5`](sig/SQLITE_FTS5.md) | SQLite FTS5 Full-Text Search virtual table module with binary-compatible shadow tables (`%_data`, `%_idx`, `%_content`, `%_docsize`, `%_config`), built-in tokenizers, BM25 ranking, `highlight`, and `snippet`. |
| [`SQLITE_PAGER`](sig/SQLITE_PAGER.md) | Transactional page cache, rollback journal, Write-Ahead Log (`WAL`), binary-compatible `-shm` WAL-index, hot-journal/WAL crash recovery, and nested savepoints. |
| [`SQLITE_PLAN`](sig/SQLITE_PLAN.md) | Cost-based SQL query planner (`ANALYZE`, `sqlite_stat1`, index and join selection, `EXPLAIN QUERY PLAN`) and Volcano resumable pull-cursor executor. |
| [`SQLITE_RTREE`](sig/SQLITE_RTREE.md) | SQLite R\*Tree spatial index virtual table modules (`rtree` float32 and `rtree_i32` int32) with binary-compatible shadow tables (`%_node`, `%_rowid`, `%_parent`), 1D to 5D bounding boxes, and custom geometry queries. |
| [`SQLITE_SCHEMA`](sig/SQLITE_SCHEMA.md) | SQLite 3 catalog (`sqlite_schema` / `sqlite_master`) loader and schema metadata structures for tables, indexes, views, triggers, and constraints. |
| [`SQLITE_SQL`](sig/SQLITE_SQL.md) | SQLite 3.45 SQL lexer, recursive-descent and Pratt expression parser, typed Abstract Syntax Tree, and `Pretty.doc` formatter. |
| [`SQLITE_VALUE`](sig/SQLITE_VALUE.md) | SQLite 3 dynamic values, storage classes, type affinities, collations, and exact SQLite arithmetic and total ordering semantics. |
| [`SQLITE_VFS`](sig/SQLITE_VFS.md) | Pluggable Virtual File System (`DiskVfs`, `MemVfs`, and Antithesis-style `SimVfs` deterministic crash and fault-injection simulator). |
| [`SQLITE_VTAB`](sig/SQLITE_VTAB.md) | Virtual Table (`VTAB`) protocol for table-valued functions and custom storage engines (including built-in `FTS5`, `R*Tree`, `json_each`, and `json_tree`). |

---

<sub>Generated by runedoc; do not edit.</sub>
