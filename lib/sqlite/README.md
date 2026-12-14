# SQLite 3 database engine

<!-- Area: Databases -->

Pure native Standard ML SQLite 3 relational database engine with byte-exact
on-disk, Rollback Journal, and cross-process WAL/SHM compatibility, built over
`lib/collections`, `lib/binary`, `lib/unicode`, `lib/encoding`, `lib/json`,
`lib/calendar`, `lib/random`, `lib/pretty`, `lib/regex`, and `Shm`, with zero
dependency on C `libsqlite3`.

Provides `SqliteValue` for dynamic SQLite 3 storage classes, affinities, exact
`Int64`-vs-`real` ordering, and `BINARY`/`NOCASE`/`RTRIM` collations;
`SqliteFormat` for 100-byte database headers, 1-to-9-byte varints, record
serial codecs in UTF-8/UTF-16le/UTF-16be, and journal/WAL/`-shm` codecs;
`SqliteVfs` (`DiskVfs`, `MemVfs`, and deterministic fault-injection `SimVfs`);
`SqlitePager` for bounded LRU page caching, 5-state POSIX locking, rollback
journals, savepoint statement journals, and live multi-process WAL + `-shm`;
`SqliteBtree` for table/index B-trees, `WITHOUT ROWID`, overflow chains,
`auto_vacuum` pointer maps, `VACUUM`, and `PRAGMA integrity_check`; `SqliteSql`
for SQLite 3.45 lexing, parsing, and `Pretty` formatting; `SqliteSchema` for
`sqlite_schema` catalog inspection; `SqliteVtab`, `SqliteFts5` (BM25,
`highlight`, `snippet`, binary-compatible shadow tables), and `SqliteRtree`
(1D-5D `rtree`/`rtree_i32` with binary-compatible shadow tables); `SqlitePlan`
for cost-based planning (`ANALYZE`/`sqlite_stat1`, `EXPLAIN QUERY PLAN`) and
Volcano pull-cursor execution; `SqliteBackup` for stepped online backups; and
the idiomatic `Sqlite` application facade (`withDb`, `withStmt`,
`withTransaction`, `withSavepoint`, typed row decoders, scalar/aggregate/window
UDFs, custom collations, authorizer, hooks, and resource limits). Rune-only per
`docs/plans/lib/sqlite.md` D9.
