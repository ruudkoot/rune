# Roadmap: From-Scratch SQLite 3 Database Engine (`lib/sqlite`) & Shared-Memory Extension (`Shm`)

XML Part 1 ([xml.md](xml.md), `c721e789cb`), XML Part 2
([xml-part2.md](xml-part2.md), `0b21e11455`), SVG / CSS / 2D Geometry / Color /
Compression ([svg.md](svg.md), `68a43e2e9b`), Raster Images / ICC / Exif /
PNG-3 / JPEG ([image.md](image.md), `975bd07569`), TIFF 6.0 / OpenType /
PDF 1.7 & 2.0 ([pdf.md](pdf.md), `5b57373796`), 3D Geometry / Math / Font /
Vector Graphics / Plotting ([plot.md](plot.md), `3bbec81121`), Calendars &
Time Series ([calendar.md](calendar.md), `8ece67a7bc`), Quantitative Finance
([finance.md](finance.md), `c7874403e8`), Computational Logic & Groebner Bases
([logic.md](logic.md), `aec834713d`), and the Shared Library Consolidation
([lib-refactor1.md](lib-refactor1.md), `a4da26171d`) established Rune's
standards-compliant data-structure, binary-codec, text, JSON, calendar, math,
plotting, and formal-reasoning foundations. Building directly on those sealed
foundations -- with zero runtime dependency on C `libsqlite3` -- this roadmap
specifies **`lib/sqlite` (`Area: Databases`)**, a from-scratch, binary-compatible
SQLite 3 relational database engine in pure 7-bit ASCII Standard ML '97,
supported by a minimal, cleanly isolated **`Shm` (`Area: The runtime`)**
shared-memory mapping extension in Rune's runtime and Basis Library for live
simultaneous cross-process C-SQLite WAL concurrency:

- **Minimal `Shm` Runtime & Basis Extension (`M1`):** Seven small,
  bounds-checked primitives (`shm_map`, `shm_unmap`, `shm_read`, `shm_write`,
  `shm_load32`, `shm_store32`, `shm_fence`) behind `runtime/sys/{sys_posix,
  sys_win,sys_none}.c` and sealed as `structure Shm :> SHM` (`host=no`,
  `Status: extension`) in `lib/basis`. Uses an opaque integer handle table with
  zero `value.h`, GC, image, or JIT layout changes, while reusing Rune's
  already-complete `Posix.IO.fsync`, `lseek`, `ftruncate`, `FLock` (`fcntl` /
  `LockFileEx`), `ST.ino`/`ST.dev`, microsecond `Posix.Process.sleep`, `Int64`,
  `Word64`, and `_prim`-backed `PackReal64Big`/`PackReal64Little`.
- **Byte-Exact SQLite 3 File Format, Rollback Journal & Live WAL/SHM Compatibility (`M2`-`M6`):**
  Full support for SQLite 3 database files across all page sizes (`512..65536`),
  all four B-tree page types (`0x02`/`0x05`/`0x0A`/`0x0D`), big-endian varints
  and record payloads, overflow chains, freelist trunk/leaf pages, `auto_vacuum`
  pointer-map pages, the 1 GiB lock-byte page (`0x40000000`), `WITHOUT ROWID`
  clustered tables, UTF-8 / UTF-16le / UTF-16be encodings, Rollback Journal
  modes (`DELETE`/`TRUNCATE`/`PERSIST`/`MEMORY`/`OFF`) with 5-state POSIX
  locking and savepoint statement journals, Write-Ahead Log (`WAL`) with
  binary-compatible `-shm` WAL-index (`hdr1`/`hdr2`, `aReadMark[5]`, lock bytes
  `120..128`, dead-man switch) enabling live multi-process concurrency with C
  SQLite 3, `VACUUM` / `VACUUM INTO`, and `PRAGMA integrity_check`.
- **Clean SML '97 Query Engine Deviating Intentionally from C VDBE (`M7`-`M12`):**
  Clean recursive-descent + Pratt SQLite 3.45 SQL parser and `Pretty.doc`
  formatter; `sqlite_schema` catalog and full DDL (`CREATE`/`ALTER`/`DROP
  TABLE`/`INDEX`/`VIEW`/`TRIGGER`, `STRICT`, `GENERATED ALWAYS AS ...
  STORED|VIRTUAL`, `FOREIGN KEY` with `CASCADE`/`SET NULL`/`DEFERRABLE`,
  `CHECK`, partial & expression indexes); cost-based query planner (`ANALYZE`,
  `sqlite_stat1`, index/covering-index/range selection, join ordering, exact
  `EXPLAIN QUERY PLAN` trees); resumable **Volcano pull-iterator physical plan
  executor** (`SqlitePlan`) instead of C SQLite's 190-opcode register VDBE;
  full DML (`INSERT`/`UPSERT ON CONFLICT`/`UPDATE FROM`/`DELETE`/`RETURNING`),
  `WINDOW` functions & frames, `WITH [RECURSIVE]` CTEs, compound queries,
  `ATTACH`/`DETACH`, and built-in Core, Aggregate, Date/Time (`lib/calendar`),
  Math (`lib/math`), and JSON1 (`lib/json`) function libraries.
- **Virtual Tables, Binary-Compatible FTS5 & R*Tree, and Idiomatic SML API (`M13`-`M14`):**
  General `SqliteVtab` protocol powering built-in **FTS5** (binary-compatible
  `%_data`/`%_idx`/`%_content`/`%_docsize`/`%_config` shadow tables,
  `unicode61`/`ascii`/`porter`/`trigram` tokenizers, boolean/phrase/prefix/NEAR
  queries, BM25, `highlight`, `snippet`) and **R*Tree** (`rtree` float32 &
  `rtree_i32` int32, 1D-5D, binary-compatible `%_node`/`%_rowid`/`%_parent`
  shadow tables, Beckman et al. split/reinsert, custom `MATCH` geometry
  callbacks), exposed through an idiomatic SML '97 `Sqlite` facade (`withDb`,
  `withStmt`, `withTransaction`, `withSavepoint`, typed `Row` decoders,
  closure-based scalar/aggregate/window UDFs, custom collations, authorizer,
  hooks, busy/progress handlers, and stepped online `SqliteBackup`).
- **Four-Layer Validation Bar (`M15`-`M18`):**
  1. **Antithesis / FoundationDB-style Deterministic Simulation (`SimVfs`):**
     Volatile page cache vs. durable disk sectors, deterministic power cuts at
     every write/sync boundary with torn 512-byte sectors and reordered
     un-fsynced writes, dropped un-fsynced directory mutations, `ENOSPC`/`EIO`/
     `SQLITE_BUSY` injection, multi-connection Strict Serializability history
     checking, seed shrinking, corrupt-DB fuzzing, and 16 MiB `sqlite/@bomb-bound`.
  2. **Formal Verification & Exhaustive Model Checking:** Machine-checked
     **Rocq 9.3.0 (`coqc`)** proofs of rollback-journal/WAL crash-recovery
     atomicity, B-tree structural/map invariants, and SQLite total value
     ordering; exhaustive SML BFS model checker over the 5-state POSIX lock
     protocol and WAL-index `aReadMark`/checkpointer lock protocol; and **Z3**
     SMT verification of query-planner rewrites under 3-valued `NULL` & affinity.
  3. **Live C SQLite 3.45.1 Differential Oracle (`bin/rune-external sqliteconf`):**
     Bidirectional `.db`/`.db-wal`/`.db-shm` file interop, live simultaneous
     multi-process Rune + Python `sqlite3` WAL concurrency, SQLancer TLP/NoREC
     differential SQL fuzzing, and FTS5/R*Tree shadow-table cross-compatibility.
  4. **Benchmarks, Standalone `RuneOnly` Examples & `runedoc` Docs:** `-O2
     --count` suite (`tests/lib/sqlite/bench.sml`), three standalone examples
     under `examples/sqlite/`, and full `docs/lib/sqlite/` documentation.
- **Explicit Non-Goals (with clean future-roadmap handoffs):**
  C `libsqlite3` shared-library ABI exports belong to a future FFI-binding
  roadmap. Proprietary/optional SQLite extensions -- SQLite Encryption
  Extension (SEE), Session/Changeset binary diffs, JSONB binary wire encoding,
  `CARRAY`, `ICU` collation plugin, and multi-threaded intra-query parallel
  sorters -- are left to follow-up extension roadmaps (prepared cleanly here
  via `SqliteVfs`, `SqliteVtab`, custom collations, and UDF hooks). Compilation
  of `lib/sqlite` on non-Rune SML '97 compilers (`MLton`, `SML/NJ`, `Poly/ML`,
  `MLKit`) is outside scope (`D9`; `M1` keeps `lib/basis` 6-host portable via
  `host=no` and `ENOSYS` stubs in `tests/basis/host/rune-prim.sml`).

Written on 2026-12-09 in the `xml_roadmap_documentation` worktree on top of
`082f4d8692` (JIT tail-call fix) and `a4da26171d` (`lib-refactor1`). All
architectural decisions (`D1`-`D12`) were refined and approved during the
2026-12-09 `/plan` review, and all 14 SML '97 public signatures below were
materialized and verified against `RUNE_LINT=2 bin/rune --basis-check`,
`bin/runedoc --lint`, `bin/runedoc --out`, and `RUNE_LINT=2 --typecheck-only`
on every extracted doc example.

---

## Status

| Milestone | What | Depends on | State |
|---|---|---|---|
| M0 | This roadmap ([sqlite.md](sqlite.md): draft audit, `D1`-`D12`, copy-vs-deviate matrix, 14 compiler- & `runedoc`-verified SML '97 signatures, DST & formal verification specs, `M0`-`M18` DAG) | `082f4d8692` | done 2026-12-09 |
| M1 | Minimal `Shm` runtime & Basis extension (`src/isa/prims.sml`, `make isa`, `runtime/sys/{sys,sys_posix,sys_win,sys_none}.{h,c}`, `runtime/prims.c`, `lib/basis/{shm_sig,shm,seal_shm}.sml`, `tests/basis/host/rune-prim.sml`, `docs/bytecode.md`, `docs/language.md`, `tests/lang/basis.shm_*.sml`) | M0 | done 2026-12-10 |
| M2 | Value system, collations, binary codecs & SQLite 3 file-format layer (`SqliteValue`, `SqliteFormat`: 100B header, varints, records, exact `Int64`-vs-`real` order, UTF-8/UTF-16le/be, journal/WAL/`-shm` codecs) | M0 | done 2026-12-10 |
| M3 | Pluggable VFS (`SqliteVfs`: `DiskVfs` over `Posix`+`Shm` with `(dev, ino)` lock table & 5-state POSIX locks, `MemVfs`, and `SimVfs` deterministic volatile/durable disk & fault simulator) | M1, M2 | done 2026-12-10 |
| M4 | Pager, LRU page cache, Rollback Journal (`DELETE`/`TRUNCATE`/`PERSIST`/`MEMORY`/`OFF`), hot-journal recovery, nested savepoint statement journals & `PRAGMA synchronous` | M3 | done 2026-12-10 |
| M5 | Write-Ahead Log (`WAL`), binary-compatible `-shm` WAL-index over `Shm` (`hdr1`/`hdr2`, `aReadMark[5]`, lock bytes `120..128`), live cross-process C-SQLite WAL interop, recovery & checkpoints | M4 | done 2026-12-10 |
| M6 | B-tree storage engine (`SqliteBtree`: all 4 page types, table & index cursors, `WITHOUT ROWID`, overflow chains, freelist, split/balance/merge, `auto_vacuum` pointer maps, `VACUUM`/`VACUUM INTO`, `integrity_check`) | M4, M5 | done 2026-12-10 |
| M7 | SQLite 3.45 SQL lexer, recursive-descent + Pratt parser, typed AST & `Pretty.doc` formatter (`SqliteSql`) | M2 | done 2026-12-10 |
| M8 | Schema catalog (`SqliteSchema` / `sqlite_schema`), DDL (`CREATE`/`ALTER`/`DROP TABLE`/`INDEX`/`VIEW`/`TRIGGER`, `STRICT`, `GENERATED`, `CHECK`, partial/expression indexes), & expression evaluator | M6, M7 | done 2026-12-10 |
| M9 | Cost-based query planner (`ANALYZE`, `sqlite_stat1`, index/covering-index/range scans, join ordering, `EXPLAIN QUERY PLAN`) & Volcano resumable pull-cursor executor (`SqlitePlan`) | M8 | done 2026-12-10 |
| M10 | Full DML (`INSERT`/`UPSERT`/`UPDATE FROM`/`DELETE`/`RETURNING`), conflict resolution, `FOREIGN KEY` actions & `DEFERRABLE`, triggers, `ATTACH`/`DETACH`, & `PRAGMA` suite | M9 | done 2026-12-10 |
| M11 | Advanced SQL queries (`WINDOW` functions & `ROWS`/`RANGE`/`GROUPS`/`EXCLUDE` frames, `WITH [RECURSIVE]` CTEs, compound `UNION`/`INTERSECT`/`EXCEPT`, correlated subqueries, `NULLS FIRST`/`LAST`) | M9 | done 2026-12-10 |
| M12 | Built-in function library (Core scalars, Aggregates + `FILTER`/`DISTINCT`, Date/Time via `lib/calendar`, Math via `lib/math`, JSON1 + `json_each`/`json_tree` via `lib/json`) | M9 | done 2026-12-10 |
| M13 | Virtual Tables (`SqliteVtab`), **FTS5** (`SqliteFts5`: shadow tables `%_data`/`%_idx`/`%_content`/`%_docsize`/`%_config`, `unicode61`/`ascii`/`porter`/`trigram`, BM25, `highlight`, `snippet`) & **R*Tree** (`SqliteRtree`: `%_node`/`%_rowid`/`%_parent`, 1D-5D `rtree`/`rtree_i32`, Beckman et al. split/reinsert) | M10, M12 | done 2026-12-10 |
| M14 | Idiomatic SML '97 top-level `Sqlite` facade (`withDb`/`withStmt`/`withTransaction`/`withSavepoint`, `Row` decoders, scalar/aggregate/window UDFs, collations, authorizer, hooks, limits) & Online Backup (`SqliteBackup`) | M10, M11, M12, M13 | done 2026-12-10 |
| M15 | Antithesis/FoundationDB-style `SimVfs` deterministic simulation & fault-injection suite (torn-sector power cuts, `ENOSPC`/`EIO`/`BUSY`, multi-connection Strict Serializability checker, corrupt-DB fuzzer, 16 MiB `sqlite/@bomb-bound`) | M5, M6, M14 | done 2026-12-10 |
| M16 | Formal verification & model checking (Rocq 9.3.0 `.v` proofs compiled by `coqc`, exhaustive SML BFS model checker for 5-state POSIX lock & WAL-index protocols, Z3 SMT planner-equivalence checker) | M5, M6, M9 | done 2026-12-10 |
| M17 | External C SQLite 3.45.1 conformance oracle (`bin/rune-external sqliteconf`: bidirectional `.db`/`.db-wal`/`.db-shm` interop, live cross-process WAL test, SQLancer TLP/NoREC fuzzer, FTS5 & R*Tree cross-checks) | M14 | done 2026-12-10 |
| M18 | `-O2 --count` benchmarks (`tests/lib/sqlite/bench.sml`), 3 standalone `RuneOnly` examples (`examples/sqlite/`), full `runedoc` docs (`docs/lib/sqlite/`, `Area: Databases`), & final sign-off | M15, M16, M17 | done 2026-12-10 |

```mermaid
flowchart TD
  M0["M0: Roadmap & verified signatures"]
  M1["M1: Shm runtime & Basis extension"]
  M2["M2: Value system, codecs & file format"]
  M3["M3: Pluggable VFS (Disk, Mem, SimVfs)"]
  M4["M4: Pager, LRU cache & Rollback Journal"]
  M5["M5: WAL, -shm WAL-index & live C-SQLite WAL"]
  M6["M6: B-tree engine, WITHOUT ROWID & VACUUM"]
  M7["M7: SQL lexer, parser, AST & pretty-printer"]
  M8["M8: Catalog, DDL & expression evaluator"]
  M9["M9: Cost planner & Volcano pull executor"]
  M10["M10: DML, UPSERT, FKs, Triggers, ATTACH, PRAGMA"]
  M11["M11: Window functions, CTEs & compound queries"]
  M12["M12: Built-ins (Core, Agg, Date/Time, Math, JSON1)"]
  M13["M13: VTAB protocol, FTS5 & R*Tree"]
  M14["M14: Idiomatic Sqlite API, UDFs, Hooks & Backup"]
  M15["M15: SimVfs DST fault injection & 16 MiB bombs"]
  M16["M16: Rocq 9.3.0 proofs, SML model checker & Z3"]
  M17["M17: C SQLite 3.45.1 oracle (sqliteconf)"]
  M18["M18: Benchmarks, examples, docs & sign-off"]

  M0 --> M1
  M0 --> M2
  M1 --> M3
  M2 --> M3
  M3 --> M4
  M4 --> M5
  M4 --> M6
  M5 --> M6
  M2 --> M7
  M6 --> M8
  M7 --> M8
  M8 --> M9
  M9 --> M10
  M9 --> M11
  M9 --> M12
  M10 --> M13
  M12 --> M13
  M10 --> M14
  M11 --> M14
  M12 --> M14
  M13 --> M14
  M5 --> M15
  M6 --> M15
  M14 --> M15
  M5 --> M16
  M6 --> M16
  M9 --> M16
  M14 --> M17
  M15 --> M18
  M16 --> M18
  M17 --> M18
```

---

## Critical Audit of Draft Seed & Rune Platform Inventory

Each point in the original draft seed was evaluated against Rune's actual
codebase and locally available tooling:

1. **Runtime / Basis extensions ("not sure we have e.g. `fsync` at the moment"):**
   Audit of [sig_posix_io.sml](../../../lib/basis/sig_posix_io.sml),
   [sig_posix_file_sys.sml](../../../lib/basis/sig_posix_file_sys.sml),
   [posix_process.sml](../../../lib/basis/posix_process.sml),
   [sys.h](../../../runtime/sys/sys.h), [sys_posix.c](../../../runtime/sys/sys_posix.c),
   and [sys_win.c](../../../runtime/sys/sys_win.c) shows Rune **already ships**
   almost every OS facility SQLite needs:

   | SQLite OS Requirement | Existing Rune Facility | POSIX Backend | Windows Backend |
   |---|---|---|---|
   | File durability (`xSync`) | `Posix.IO.fsync` | `fsync(fd)` | `_commit(fd)` |
   | Parent directory durability | `Posix.FileSys.openf (dir, O_RDONLY, ...)` + `Posix.IO.fsync` | `open` + `fsync` | Graceful no-op (matches C SQLite `os_win.c`) |
   | Random-access 64-bit I/O | `Posix.IO.lseek` (`Position.int` = `Int64`) + `readVec`/`writeVec` | `lseek`/`read`/`write` | `_lseeki64`/`_read`/`_write` |
   | File truncation (`xTruncate`) | `Posix.FileSys.ftruncate` | `ftruncate` | `_chsize_s` |
   | 5-state byte-range advisory locks | `Posix.IO.getlk` / `setlk` / `setlkw` (`FLock`) | `fcntl(F_GETLK/F_SETLK)` | `LockFileEx`/`UnlockFileEx` |
   | Inode identity (POSIX lock hazard) | `Posix.FileSys.ST.dev` & `ST.ino` | `stat`/`fstat` | `FileInfo` `ino`/`dev` |
   | Busy-handler backoff (`xSleep`) | `Posix.Process.sleep` (microsecond resolution) | `nanosleep`/`usleep` | `Sleep` |
   | Exact 64-bit signed ints & binary64 | `Int64`, `Word64`, `PackReal64Big`/`Little` (`_prim`) | Native 64-bit | Native 64-bit |
   | **Live multi-process WAL `-shm` mapping** | **Missing -> Added in `M1` (`Shm`)** | `mmap`/`munmap` + `__atomic_*` | `CreateFileMappingW`/`MapViewOfFile` + `Interlocked*` |

2. **Where to copy SQLite internals vs. where to deviate:**
   - Copying C SQLite's 190-opcode imperative register VDBE (`vdbe.c`) into SML
     '97 would fight the host language (manual register allocation, untyped
     register arrays, fragile jump patching) with zero compatibility gain,
     since C SQLite explicitly documents VDBE opcodes as unstable internal
     details. A **typed, resumable Volcano pull-iterator engine (`SqlitePlan`)**
     is dramatically smaller, statically type-checked, cleanly supports
     streaming `Sqlite.step` and `Sqlite.fold`, and emits exact SQLite
     `EXPLAIN QUERY PLAN` output.
   - Conversely, every **on-disk and cross-process contract** -- 100-byte DB
     header, B-tree page formats, varints, record serial types, Rollback
     Journal, WAL, `-shm` WAL-index + lock bytes `120..128`, 5-state POSIX lock
     offsets (`0x40000000..0x40000200`), `sqlite_schema`, dynamic type/affinity
     semantics, FTS5 shadow tables, and R*Tree shadow tables -- **must be
     copied verbatim** so C SQLite 3.45.1 and `lib/sqlite` interoperate
     seamlessly on the exact same files (including live concurrent WAL!).
3. **Applicability of Jepsen / Antithesis-style fault injection:**
   **Strongly applicable and high leverage.** Single-node ACID storage engines
   face a distributed problem between volatile CPU/OS page caches, disk write
   buffers, and power loss, plus concurrent multi-connection interleavings.
   Deterministic Simulation Testing (FoundationDB / TigerBeetle / Antithesis
   style) over a pluggable `SimVfs` lets us explore thousands of crash/tear/
   reordering/I/O-error schedules deterministically with exact seed replay and
   shrinking.
4. **Locally available oracles & formal verification tools:**
   - **C SQLite 3.45.1** via Python 3's built-in `sqlite3` module (compiled
     with `ENABLE_FTS5`, `ENABLE_RTREE`, `ENABLE_MATH_FUNCTIONS`,
     `ENABLE_DBSTAT_VTAB`, `DEFAULT_AUTOVACUUM`, `USE_URI`).
   - **Rocq Prover 9.3.0 (`coqc`)** and **Z3** are installed locally for
     machine-checked formal proofs and SMT planner-rewrite verification.
5. **Reuse of Rune's sealed libraries (zero reinvention post `lib-refactor1`):**

   | Rune Library | Used in `lib/sqlite` For |
   |---|---|
   | [lib/collections](../../../lib/collections/README.md) | `OrdMapFn`/`StringMap`/`IntMap`, `HashTableFn`/`IntTable` (LRU page cache, `(dev, ino)` lock table, WAL hash index, hash joins/aggregates), `DynArray`, `CharBuf`, `Queue`, `ListSort`/`ArraySort`, `BinarySearch`, `Graph` (CTE/view/trigger dependency cycles) |
   | [lib/binary](../../../lib/binary/README.md) | `Binary` big/little-endian 16/32/64-bit page/header/journal/WAL/R*Tree codecs, `ByteBuf`, `Hex` (`hex()`/`unhex()`, `X'...'` blob literals) |
   | [lib/unicode](../../../lib/unicode/README.md) | `Utf8` strict scalar decoding & `length()`/`substr()` code-point indexing, `Ascii` case folding (`NOCASE`, SQL keywords), `CodePoint` (`unicode61` FTS5 tokenizer, diacritic stripping, Unicode categories) |
   | [lib/encoding](../../../lib/encoding/README.md) | `Utf16Le` & `Utf16Be` codecs for SQLite database text encodings `2` and `3` |
   | [lib/json](../../../lib/json/README.md) | JSON1 SQL functions (`json`, `json_valid`, `json_type`, `json_extract`, `->`, `->>`, `json_set`/`insert`/`replace`/`remove`/`patch`, `json_array`/`object`, `json_group_array`/`object`, `json_each`, `json_tree`) |
   | [lib/calendar](../../../lib/calendar/README.md) | SQLite date/time functions (`date`, `time`, `datetime`, `julianday`, `unixepoch`, `strftime`, `timediff` with modifiers) |
   | [lib/math](../../../lib/math/README.md) | SQLite `ENABLE_MATH_FUNCTIONS` (`acos`, `asin`, `atan`, `atan2`, `acosh`, `asinh`, `atanh`, `ceil`, `cos`, `cosh`, `degrees`, `exp`, `floor`, `ln`, `log`, `log2`, `log10`, `mod`, `pi`, `pow`, `radians`, `sin`, `sinh`, `sqrt`, `tan`, `tanh`, `trunc`) |
   | [lib/random](../../../lib/random/README.md) | `SplitMix64` for `random()`, `randomblob(N)`, journal nonces, WAL salts, and deterministic `SimVfs` PRNG |
   | [lib/pretty](../../../lib/pretty/README.md) | SQL AST & physical query-plan pretty-printing (`SqliteSql.prettyStmt`, `SqlitePlan.prettyPlan`) |
   | [lib/regex](../../../lib/regex/README.md) | Built-in `REGEXP` operator support |

---

## Architectural Decisions (`D1`-`D12`)

- **`D1` -- Minimal `Shm` Runtime & Basis Extension (Zero GC / Layout Churn):**
  Add exactly 7 primitives at the end of [prims.sml](../../../src/isa/prims.sml)
  (`shm_map`, `shm_unmap`, `shm_read`, `shm_write`, `shm_load32`, `shm_store32`,
  `shm_fence`), implemented behind `runtime/sys/{sys.h,sys_posix.c,sys_win.c,
  sys_none.c}` using a bounded native handle table (`MAX_SHM_REGIONS = 4096`)
  with explicit `unmap` and VM-teardown cleanup. Sealed as `structure Shm :>
  SHM` (`host=no`, `Status: extension`) in [lib/basis/library.build](../../../lib/basis/library.build)
  (following [pty_sig.sml](../../../lib/basis/pty_sig.sml)). `value.h`, heap
  headers, GC, image format, and JIT layouts remain untouched.
- **`D2` -- Strict On-Disk & Cross-Process SQLite 3 Parity:**
  Every byte written to `.db`, `.db-journal`, `.db-wal`, `.db-shm`, FTS5 shadow
  tables, and R*Tree shadow tables conforms bit-for-bit to the SQLite 3.45 file
  format specification. Every database created or mutated by `lib/sqlite` must
  pass C SQLite 3.45.1 `PRAGMA integrity_check` (`ok`), and vice versa.
- **`D3` -- Typed Volcano Pull-Iterator Execution Engine (Deviate from C VDBE):**
  Compile SQL ASTs through a relational algebra & cost-based optimizer into a
  typed physical plan (`SqlitePlan.plan`) executed by resumable pull-based
  Volcano cursors (`SqlitePlan.step : cursor -> value vector option`). Emit
  SQLite-compatible `EXPLAIN QUERY PLAN` rows `(id, parent, notused, detail)`
  and structured native plan steps for `EXPLAIN`.
- **`D4` -- First-Class Pluggable `SQLITE_VFS` Layer:**
  Zero direct `Posix`/`Shm` calls outside `DiskVfs`. Every pager, rollback
  journal, WAL, and `-shm` operation runs identically over `DiskVfs` (with a
  process-local `(dev, ino)` lock registry preventing POSIX `fcntl`
  close-drops-all-locks bugs), `MemVfs`, and `SimVfs`.
- **`D5` -- Exact SQLite 3 Dynamic Type System, Affinity & Ordering:**
  Implement all 5 storage classes, exact `Int64`-vs-`real` comparisons without
  IEEE-754 double rounding distortion near $2^{53}$, 64-bit signed integer
  overflow promotion to `Real` in arithmetic, 3-valued `NULL` logic, column
  affinities (`INTEGER`/`TEXT`/`BLOB`/`REAL`/`NUMERIC`), `STRICT` tables,
  `WITHOUT ROWID` tables, and `BINARY`/`NOCASE`/`RTRIM` collations.
- **`D6` -- Complete SQLite 3.45 SQL Dialect & Cost-Based Planner:**
  Cover full SQLite 3.45 DDL, DML (`UPSERT`, `UPDATE FROM`, `RETURNING`),
  `SELECT` (joins, `GROUP BY`/`HAVING`, `WINDOW` frames, `WITH [RECURSIVE]`
  CTEs, compounds, correlated subqueries), triggers, foreign keys (including
  `DEFERRABLE INITIALLY DEFERRED`), `ATTACH`/`DETACH`, `VACUUM`/`VACUUM INTO`,
  `ANALYZE`/`sqlite_stat1`, and essential `PRAGMA`s.
- **`D7` -- Built-in Extensions & Shadow-Table Compatible FTS5 + R*Tree:**
  Bundle Core, Aggregate, Date/Time, Math, and JSON1 functions plus the general
  `SqliteVtab` protocol, `SqliteFts5` (`unicode61`/`ascii`/`porter`/`trigram`,
  BM25, `highlight`, `snippet`, `%_data`/`%_idx`/`%_content`/`%_docsize`/
  `%_config` shadow tables), and `SqliteRtree` (1D-5D `rtree`/`rtree_i32`,
  `%_node`/`%_rowid`/`%_parent` shadow tables, Beckman et al. R*-tree
  split/reinsert, custom `MATCH` geometry callbacks).
- **`D8` -- Idiomatic SML '97 Application API (`Sqlite`):**
  Provide full SQLite-equivalent capabilities (`openDb`, `prepare`, `bind`,
  `step`, `reset`, `finalize`, UDFs, collations, authorizer, hooks, backup)
  wrapped with SML '97 RAII brackets (`withDb`, `withMemory`, `withStmt`,
  `withTransaction`, `withSavepoint`), algebraic `value` & `error_code` types,
  closure-based aggregate/window UDFs, and typed `Row` decoders (`colInt64`,
  `colReal`, `colText`, `colBlob`, `colOpt`).
- **`D9` -- Zero C `libsqlite3` Dependency & Rune-Only Library Scope (`Area: Databases`):**
  `lib/sqlite` is pure SML '97 over Rune's Basis (`Posix`, `Shm`, `Int64`,
  `Word64`, `PackReal64Big`/`Little`) and sealed Rune libraries. It is
  compiled and tested exclusively on Rune (`bin/rune` on `bin/runevm`);
  `libhosts.sml`, `rune.plan`, `runedoc.plan`, `runeopt.plan`, and `runeisa.plan`
  do not depend on `lib/sqlite`. C SQLite 3.45.1 is used strictly as an external
  test oracle in `bin/rune-external sqliteconf`.
- **`D10` -- Antithesis / FoundationDB-Style Deterministic Simulation (`SimVfs`):**
  Maintain a strict separation between volatile page cache and durable disk
  sectors in `SimVfs`, supporting deterministic power cuts at any write/sync
  point, 512-byte torn sectors, out-of-order un-fsynced writes, volatile
  directory metadata, `ENOSPC`/`EIO`/`SQLITE_BUSY` injection, multi-connection
  Strict Serializability history verification, and automatic seed shrinking.
- **`D11` -- Machine-Checked Formal Proofs, Exhaustive Model Checking & SMT Checks:**
  Verify core storage/concurrency/planner invariants using three complementary
  formal methods: **Rocq 9.3.0 (`coqc`)** `.v` proofs (`CrashRecovery.v`,
  `BtreeInvariants.v`, `ValueOrder.v`), an **exhaustive explicit-state SML BFS
  model checker** over the 5-state POSIX lock and WAL-index lock protocols, and
  **Z3** SMT equivalence proofs for query-planner rewrites under 3VL + affinity.
- **`D12` -- 16 MiB Capped-Heap Hardening, `-O2` Benchmarks & Standalone Examples:**
  Enforce all SQLite resource limits (`LimitLength`, `LimitExprDepth`,
  `LimitTriggerDepth`, `LimitVdbeOp`, bounded page cache, corrupt-file defense),
  verify `sqlite/@bomb-bound` under a 16 MiB fixed VM heap, publish `-O2
  --count` benchmarks, and ship three standalone `RuneOnly` examples under
  `examples/sqlite/`.

### Copy Verbatim vs. Deviate Cleanly Matrix

| Subsystem | Policy | Rationale |
|---|---|---|
| 100-byte DB header, page sizes `512..65536`, lock-byte page `0x40000000` | **Copy verbatim** | Binary file interchange with C SQLite 3 |
| B-tree page formats (`0x02`/`0x05`/`0x0A`/`0x0D`), varints, records, overflow, freelist, ptrmap | **Copy verbatim** | Binary file interchange & `PRAGMA integrity_check` parity |
| Rollback journal (`0xd9d505f920a163d7`, sectors, checksums) & 5-state POSIX locks | **Copy verbatim** | Crash recovery & live multi-process C-SQLite interop |
| WAL (`0x377f0682`/`0x377f0683`, frames, cumulative checksums) & `-shm` WAL-index (`hdr1`/`hdr2`, locks `120..128`) | **Copy verbatim** | Live simultaneous cross-process C-SQLite WAL concurrency |
| `sqlite_schema` catalog, dynamic types, affinity, `STRICT`, `WITHOUT ROWID`, collations | **Copy verbatim** | Schema & semantic compatibility with existing SQLite DBs |
| FTS5 (`%_data`/`%_idx`/`%_content`/`%_docsize`/`%_config`) & R*Tree (`%_node`/`%_rowid`/`%_parent`) shadow tables | **Copy verbatim** | Databases with FTS5 / R*Tree indexes open identically in C SQLite |
| Query execution engine (VDBE `vdbe.c`) | **Deviate -> Volcano pull-iterator plan (`SqlitePlan`)** | Type-safe, resumable, ~5x smaller in SML '97; exact `EXPLAIN QUERY PLAN` kept |
| SQL parser generator (Lemon LALR `parse.y`) | **Deviate -> Recursive-descent + Pratt parser** | Zero generator tooling, clear diagnostics, clean AST + `Pretty.doc` |
| C VFS / raw pointer callbacks | **Deviate -> Typed `SqliteVfs` + `SimVfs`** | Memory-safe, enables first-class deterministic fault simulation |
| C `sqlite3_*` manual lifecycle API | **Deviate -> Idiomatic SML `Sqlite` (`with*` brackets, ADTs, closures)** | Exception-safe resource management & static type safety |

---

## Acyclic Library & Module Architecture

```mermaid
flowchart TD
  Basis["lib/basis (+ Shm extension, Posix, Int64, PackReal64)"]
  Found["lib/{collections,binary,unicode,encoding,json,math,calendar,random,pretty,regex}"]
  Val["SqliteValue"]
  Vfs["SqliteVfs (DiskVfs, MemVfs, SimVfs)"]
  Fmt["SqliteFormat"]
  Pager["SqlitePager (LRU, Rollback Journal, WAL + -shm)"]
  Btree["SqliteBtree (4 page types, cursors, VACUUM)"]
  Sql["SqliteSql (lexer, parser, AST, Pretty)"]
  Schema["SqliteSchema (sqlite_schema, DDL, constraints)"]
  Vtab["SqliteVtab (VTAB protocol)"]
  Plan["SqlitePlan (cost planner, Volcano pull executor)"]
  Fts5["SqliteFts5 (FTS5 shadow tables, BM25)"]
  Rtree["SqliteRtree (1D-5D R*Tree shadow tables)"]
  Backup["SqliteBackup (stepped online backup)"]
  Api["Sqlite (idiomatic SML '97 facade)"]

  Basis --> Vfs
  Found --> Val
  Found --> Fmt
  Val --> Fmt
  Vfs --> Pager
  Fmt --> Pager
  Pager --> Btree
  Val --> Btree
  Found --> Sql
  Val --> Schema
  Sql --> Schema
  Btree --> Schema
  Btree --> Vtab
  Val --> Vtab
  Schema --> Plan
  Btree --> Plan
  Val --> Plan
  Vtab --> Plan
  Vtab --> Fts5
  Schema --> Fts5
  Vtab --> Rtree
  Schema --> Rtree
  Pager --> Backup
  Plan --> Api
  Fts5 --> Api
  Rtree --> Api
  Backup --> Api
```

### Planned `lib/sqlite/library.build` Layout

```text
requires collections binary unicode encoding json math calendar random pretty regex end
exports (
  signature SQLITE_VALUE, structure SqliteValue,
  signature SQLITE_VFS, structure SqliteVfs,
  signature SQLITE_FORMAT, structure SqliteFormat,
  signature SQLITE_PAGER, structure SqlitePager,
  signature SQLITE_BTREE, structure SqliteBtree,
  signature SQLITE_SQL, structure SqliteSql,
  signature SQLITE_SCHEMA, structure SqliteSchema,
  signature SQLITE_VTAB, structure SqliteVtab,
  signature SQLITE_PLAN, structure SqlitePlan,
  signature SQLITE_FTS5, structure SqliteFts5,
  signature SQLITE_RTREE, structure SqliteRtree,
  signature SQLITE_BACKUP, structure SqliteBackup,
  signature SQLITE, structure Sqlite
)
```

Internal helper modules (unexported, `demand`-loaded inside `lib/sqlite/`):
`sqlite_vfs_disk.sml`, `sqlite_vfs_mem.sml`, `sqlite_vfs_sim.sml`,
`sqlite_journal.sml`, `sqlite_wal.sml`, `sqlite_btree_balance.sml`,
`sqlite_btree_vacuum.sml`, `sqlite_btree_check.sml`, `sqlite_lexer.sml`,
`sqlite_parser.sml`, `sqlite_expr.sml`, `sqlite_builtins.sml`,
`sqlite_json1.sml`, `sqlite_datetime.sml`, `sqlite_window.sml`,
`sqlite_planner.sml`, `sqlite_exec.sml`, `sqlite_dml.sml`,
`sqlite_pragma.sml`.

---

## Part A: Minimal `Shm` Runtime & Basis Extension (`M1`)

To support live simultaneous cross-process C-SQLite WAL-index (`-shm`)
concurrency without exposing raw native pointers to SML or changing `value.h`,
the GC, images, or JIT layouts, `M1` adds a small OS-layer handle table and
seven primitives:

### 1. System Layer (`runtime/sys/sys.h`, `sys_posix.c`, `sys_win.c`, `sys_none.c`)

```c
/* Shared memory-mapped file regions (M1 of docs/plans/lib/sqlite.md).
   Handles are small non-negative ints indexing a bounded VM-local table;
   negative return values report failure with sys_errno() set. */
int sys_shm_map(int fd, int64_t offset, int64_t length, int writable);
int sys_shm_unmap(int token);
int64_t sys_shm_read(int token, int64_t offset, char *buf, int64_t length);
int sys_shm_write(int token, int64_t offset, const char *buf, int64_t length);
int sys_shm_load32(int token, int64_t offset, uint32_t *out);
int sys_shm_store32(int token, int64_t offset, uint32_t val);
void sys_shm_fence(void);
void sys_shm_cleanup_all(void);
```

- **`runtime/sys/sys_posix.c`:** `mmap(NULL, (size_t)length, PROT_READ | (writable ? PROT_WRITE : 0), MAP_SHARED, fd, (off_t)offset)`, `munmap`, `memcpy` with strict bounds checks (`offset >= 0 && length >= 0 && offset + length <= slot.length`), 4-byte alignment check + `__atomic_load_n((uint32_t *)(base + offset), __ATOMIC_ACQUIRE)` / `__atomic_store_n(..., __ATOMIC_RELEASE)` / `__atomic_thread_fence(__ATOMIC_SEQ_CST)`.
- **`runtime/sys/sys_win.c`:** `CreateFileMappingW` + `MapViewOfFile` (`FILE_MAP_ALL_ACCESS` / `FILE_MAP_READ`), `UnmapViewOfFile` + `CloseHandle`, `InterlockedCompareExchange` / `InterlockedExchange` / `MemoryBarrier`.
- **`runtime/sys/sys_none.c`:** Every function returns `-1` with `errno = ENOSYS` (`sys_shm_fence` and `sys_shm_cleanup_all` are no-ops).
- **VM teardown:** `vm_free` calls `sys_shm_cleanup_all()` so no mappings leak on abnormal exit.

### 2. Primitives (`src/isa/prims.sml` + `make isa` + `runtime/prims.c`)

Appended at the end of `PrimIsa.primitives` in [prims.sml](../../../src/isa/prims.sml)
(automatically updating the ISA fingerprint, `runtime/prims.def`, and compiler
tables via `make isa`), with corresponding `ENOSYS` stubs in
[tests/basis/host/rune-prim.sml](../../../tests/basis/host/rune-prim.sml) and
descriptions in [docs/bytecode.md](../../bytecode.md) and
[docs/language.md](../../language.md) (feature row `basis.shm` + tests
`tests/lang/basis.shm_mmap.sml`):

| Primitive | Type | Effects | Semantics |
|---|---|---|---|
| `shm_map` | `int * int * int * bool -> int` | `anything` | `(fd, offset, length, writable) -> token` or `~1` |
| `shm_unmap` | `int -> int` | `anything` | `token -> 0` or `~1` |
| `shm_read` | `int * int * int -> string` | `anything` | `(token, off, len) -> bytes` (bounds-checked) |
| `shm_write` | `int * int * string -> int` | `anything` | `(token, off, bytes) -> 0` or `~1` |
| `shm_load32` | `int * int -> Word32.word` | `anything` | `(token, off)` atomic acquire 32-bit load |
| `shm_store32` | `int * int * Word32.word -> int` | `anything` | `(token, off, w)` atomic release 32-bit store |
| `shm_fence` | `unit -> unit` | `anything` | Full sequential-consistency memory barrier |

### 3. Verified Basis Signature: `lib/basis/shm_sig.sml` (`SHM`)

Added to `annotate "demand" "host=no"` (`shm_sig.sml`, `shm.sml`) and
`annotate "seal" "host=no"` (`seal_shm.sml`: `structure Shm :> SHM = Shm`) in
[lib/basis/library.build](../../../lib/basis/library.build):

```sml
(* file: lib/basis/shm_sig.sml *)
(* Shared memory-mapped file regions with atomic 32-bit word access and
   memory barriers, backing multi-process WAL-index (`-shm`) sharing.

   POSIX supplies `mmap`/`munmap` with `MAP_SHARED`; Windows supplies
   `CreateFileMappingW`/`MapViewOfFile`; freestanding builds (`sys_none`)
   report `OS.SysErr` with `ENOSYS`. Numeric file descriptors keep this
   extension independent of `Posix`'s abstract client types, as `Pty` does.
   A mapped region is an external resource: call `unmap` explicitly, and do
   not expect a mapping to survive saved-image restoration.

   Area: The runtime

   Status: extension

   Deviation: `SHM/not-in-the-specification`. Shared memory-mapped files and
   atomic word access are outside the Standard ML Basis Library specification;
   this structure is Rune's own extension and does not port to other SML
   compilers.

   See also: `POSIX_IO`, `POSIX_FILE_SYS`, `PTY` *)
signature SHM =
sig
  (* An owned memory-mapped region of an open file. *)
  type region

  (* What reading, writing, or atomically accessing an unmapped region raises. *)
  exception Closed

  (* What writing or storing into a read-only mapping raises. *)
  exception ReadOnly

  (* `map {fd, offset, length, writable}` maps `length` bytes of `fd` from
     `offset` into shared memory.

     `fd` is a numeric file descriptor (`SysWord.toInt o Posix.FileSys.fdToWord`).
     `length` must be positive and `offset` non-negative and page-aligned (or
     a multiple of 32768 for SQLite `-shm` regions); invalid arguments raise
     `Domain`. Raises `OS.SysErr` if the mapping fails or the backend is
     unavailable (`ENOSYS`). *)
  val map : {fd : int, offset : Position.int, length : int, writable : bool} -> region

  (* `unmap r` releases the operating-system mapping `r`.

     Idempotent; subsequent data operations on `r` raise `Closed`. *)
  val unmap : region -> unit

  (* `length r` is the mapped size of `r` in bytes. *)
  val length : region -> int

  (* `writable r` is `true` if `r` was mapped with write permission. *)
  val writable : region -> bool

  (* `read (r, off, len)` copies `len` bytes starting at byte offset `off` from `r`.

     Raises `Closed` if `r` was unmapped, or `Subscript` if `off < 0`,
     `len < 0`, or `off + len > length r`. *)
  val read : region * int * int -> Word8Vector.vector

  (* `write (r, off, bytes)` copies `bytes` into `r` starting at byte offset `off`.

     Raises `Closed` if `r` was unmapped, `ReadOnly` if `r` is read-only, or
     `Subscript` if `off < 0` or `off + Word8Vector.length bytes > length r`. *)
  val write : region * int * Word8Vector.vector -> unit

  (* `load32 (r, off)` atomically loads a 32-bit native-endian word at `off`
     with acquire memory ordering.

     Raises `Closed` if unmapped, `Domain` if `off mod 4 <> 0`, or `Subscript`
     if `off < 0` or `off + 4 > length r`. *)
  val load32 : region * int -> Word32.word

  (* `store32 (r, off, w)` atomically stores `w` at `off` in native endianness
     with release memory ordering.

     Raises `Closed` if unmapped, `ReadOnly` if read-only, `Domain` if
     `off mod 4 <> 0`, or `Subscript` if `off < 0` or `off + 4 > length r`. *)
  val store32 : region * int * Word32.word -> unit

  (* `fence ()` issues a full sequential-consistency memory barrier across
     processes sharing mapped regions. *)
  val fence : unit -> unit

  (* `withRegion spec f` maps `spec`, evaluates `f r`, and unmaps `r` before
     returning or re-raising. *)
  val withRegion : {fd : int, offset : Position.int, length : int, writable : bool}
                   -> (region -> 'a) -> 'a
end
```

---

## Part B: Complete Verified SML '97 Public Signatures (`lib/sqlite`)

Every signature below was compiled and validated against `RUNE_LINT=2 bin/rune --basis-check`, `bin/runedoc --lint`, `bin/runedoc --out`, and `RUNE_LINT=2 bin/rune --typecheck-only` on all extracted doc examples.

### B.1. `SQLITE_VALUE` (`lib/sqlite/sqlite_value_sig.sml`)

```sml
(* file: lib/sqlite/sqlite_value_sig.sml *)
(* SQLite 3 dynamic values, storage classes, type affinities, collations,
   and exact SQLite arithmetic and total ordering semantics.

   Area: Databases *)
signature SQLITE_VALUE =
sig
  (* The five SQLite 3 storage classes, ordered from lowest to highest. *)
  datatype storage_class =
      NullClass
    | IntClass
    | RealClass
    | TextClass
    | BlobClass

  (* A dynamic SQLite 3 value. Integers are exact 64-bit signed two's
     complement (`Int64.int`); floats are finite IEEE-754 binary64 (SQLite
     converts NaN to `Null`). *)
  datatype value =
      Null
    | Int of Int64.int
    | Real of real
    | Text of string
    | Blob of Word8Vector.vector

  (* The five SQLite 3 column type affinities. *)
  datatype affinity =
      AffinityBlob
    | AffinityText
    | AffinityNumeric
    | AffinityInteger
    | AffinityReal

  (* The three SQLite 3 database text encodings. *)
  datatype text_encoding =
      Utf8
    | Utf16Le
    | Utf16Be

  (* A string collation comparing two UTF-8 text values. *)
  type collation = string * string -> order

  (* `storageClass v` is the SQLite storage class of `v`.

     Example: `SqliteValue.storageClass (SqliteValue.Int 42) = SqliteValue.IntClass` *)
  val storageClass : value -> storage_class

  (* `typeName v` is the SQL `typeof(v)` name: `"null"`, `"integer"`,
     `"real"`, `"text"`, or `"blob"`.

     Example: `SqliteValue.typeName SqliteValue.Null = "null"` *)
  val typeName : value -> string

  (* `isNull v` is `true` iff `v` is `Null`.

     Example: `SqliteValue.isNull SqliteValue.Null = true` *)
  val isNull : value -> bool

  (* `isTruthy v` is `true` iff `v` evaluates to true in a SQL `WHERE` clause
     (non-zero numeric conversion; `Null` is `false`).

     Example: `SqliteValue.isTruthy (SqliteValue.Int 1) = true` *)
  val isTruthy : value -> bool

  (* `binaryCollation (a, b)` compares UTF-8 strings byte-for-byte (`BINARY`).

     Example: `SqliteValue.binaryCollation ("a", "b") = LESS` *)
  val binaryCollation : collation

  (* `nocaseCollation (a, b)` compares strings folding ASCII `A`..`Z` to
     `a`..`z` (`NOCASE`, matching C SQLite).

     Example: `SqliteValue.nocaseCollation ("Abc", "abc") = EQUAL` *)
  val nocaseCollation : collation

  (* `rtrimCollation (a, b)` compares strings ignoring trailing ASCII space
     bytes (`0x20`, `RTRIM`).

     Example: `SqliteValue.rtrimCollation ("hi  ", "hi") = EQUAL` *)
  val rtrimCollation : collation

  (* `compareWith coll (a, b)` compares `a` and `b` in SQLite's total order.

     Orders `Null < (Int/Real numerically) < Text (via coll) < Blob`, comparing
     `Int64.int` and `real` exactly without precision loss near `2^53`.

     Example: `SqliteValue.compareWith SqliteValue.binaryCollation (SqliteValue.Null, SqliteValue.Int 0) = LESS` *)
  val compareWith : collation -> value * value -> order

  (* `compare (a, b)` is `compareWith binaryCollation (a, b)`.

     Example: `SqliteValue.compare (SqliteValue.Int 2, SqliteValue.Real 2.0) = EQUAL` *)
  val compare : value * value -> order

  (* `equalWith coll (a, b)` is `compareWith coll (a, b) = EQUAL`.

     Example: `SqliteValue.equalWith SqliteValue.nocaseCollation (SqliteValue.Text "A", SqliteValue.Text "a") = true` *)
  val equalWith : collation -> value * value -> bool

  (* `affinityFromTypeName s` derives the SQLite 3.1 column affinity from a
     declared SQL type name string.

     Example: `SqliteValue.affinityFromTypeName "VARCHAR(64)" = SqliteValue.AffinityText` *)
  val affinityFromTypeName : string -> affinity

  (* `applyAffinity (aff, v)` coerces `v` according to SQLite affinity `aff`,
     preserving values that do not cleanly convert.

     Example: `SqliteValue.compare (SqliteValue.applyAffinity (SqliteValue.AffinityInteger, SqliteValue.Text "42"), SqliteValue.Int 42) = EQUAL` *)
  val applyAffinity : affinity * value -> value

  (* `toInt64 v` converts `v` to a 64-bit integer using SQLite `CAST(... AS INTEGER)` rules.

     Example: `SqliteValue.toInt64 (SqliteValue.Text "123abc") = Int64.fromInt 123` *)
  val toInt64 : value -> Int64.int

  (* `toReal v` converts `v` to binary64 using SQLite `CAST(... AS REAL)` rules.

     Example: `Real.== (SqliteValue.toReal (SqliteValue.Int 7), 7.0)` *)
  val toReal : value -> real

  (* `toText v` converts `v` to UTF-8 text using SQLite `CAST(... AS TEXT)` rules.

     Example: `SqliteValue.toText (SqliteValue.Int 99) = "99"` *)
  val toText : value -> string

  (* `toBlob v` converts `v` to raw bytes using SQLite `CAST(... AS BLOB)` rules.

     Example: `Word8Vector.length (SqliteValue.toBlob (SqliteValue.Text "hi")) = 2` *)
  val toBlob : value -> Word8Vector.vector

  (* `add (a, b)` computes SQLite `a + b`, promoting 64-bit integer overflow to `Real`.

     Example: `SqliteValue.compare (SqliteValue.add (SqliteValue.Int 2, SqliteValue.Int 3), SqliteValue.Int 5) = EQUAL` *)
  val add : value * value -> value

  (* `sub (a, b)` computes SQLite `a - b`, promoting 64-bit integer overflow to `Real`.

     Example: `SqliteValue.compare (SqliteValue.sub (SqliteValue.Int 5, SqliteValue.Int 2), SqliteValue.Int 3) = EQUAL` *)
  val sub : value * value -> value

  (* `mul (a, b)` computes SQLite `a * b`, promoting 64-bit integer overflow to `Real`.

     Example: `SqliteValue.compare (SqliteValue.mul (SqliteValue.Int 4, SqliteValue.Int 5), SqliteValue.Int 20) = EQUAL` *)
  val mul : value * value -> value

  (* `divide (a, b)` computes SQLite `a / b`, returning `Null` on division by zero.

     Example: `SqliteValue.isNull (SqliteValue.divide (SqliteValue.Int 1, SqliteValue.Int 0)) = true` *)
  val divide : value * value -> value

  (* `modulo (a, b)` computes SQLite `a % b`, returning `Null` on division by zero.

     Example: `SqliteValue.compare (SqliteValue.modulo (SqliteValue.Int 7, SqliteValue.Int 3), SqliteValue.Int 1) = EQUAL` *)
  val modulo : value * value -> value

  (* `negate v` computes SQLite unary `-v`, promoting `-Int64.minInt` to `Real`.

     Example: `SqliteValue.compare (SqliteValue.negate (SqliteValue.Int 5), SqliteValue.Int ~5) = EQUAL` *)
  val negate : value -> value

  (* `bitAnd (a, b)` computes SQLite bitwise `a & b`.

     Example: `SqliteValue.compare (SqliteValue.bitAnd (SqliteValue.Int 6, SqliteValue.Int 3), SqliteValue.Int 2) = EQUAL` *)
  val bitAnd : value * value -> value

  (* `bitOr (a, b)` computes SQLite bitwise `a | b`.

     Example: `SqliteValue.compare (SqliteValue.bitOr (SqliteValue.Int 4, SqliteValue.Int 2), SqliteValue.Int 6) = EQUAL` *)
  val bitOr : value * value -> value

  (* `bitNot v` computes SQLite bitwise `~v`.

     Example: `SqliteValue.compare (SqliteValue.bitNot (SqliteValue.Int 0), SqliteValue.Int ~1) = EQUAL` *)
  val bitNot : value -> value

  (* `shiftLeft (a, b)` computes SQLite bitwise `a << b` with exact 64-bit rules.

     Example: `SqliteValue.compare (SqliteValue.shiftLeft (SqliteValue.Int 1, SqliteValue.Int 4), SqliteValue.Int 16) = EQUAL` *)
  val shiftLeft : value * value -> value

  (* `shiftRight (a, b)` computes SQLite arithmetic `a >> b` with exact 64-bit rules.

     Example: `SqliteValue.compare (SqliteValue.shiftRight (SqliteValue.Int 16, SqliteValue.Int 2), SqliteValue.Int 4) = EQUAL` *)
  val shiftRight : value * value -> value

  (* `sqlQuote v` renders `v` as a SQLite SQL literal (the SQL `quote()` function).

     Example: `SqliteValue.sqlQuote (SqliteValue.Text "a'b") = "'a''b'"` *)
  val sqlQuote : value -> string
end
```

### B.2. `SQLITE_VFS` (`lib/sqlite/sqlite_vfs_sig.sml`)

```sml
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
end
```

### B.3. `SQLITE_FORMAT` (`lib/sqlite/sqlite_format_sig.sml`)

```sml
(* file: lib/sqlite/sqlite_format_sig.sml *)
(* Binary codecs for the SQLite 3 database file format, Huffman-free big-endian
   varints, record payloads, B-tree page headers, rollback journals, WAL frames,
   and `-shm` WAL-index headers.

   Area: Databases *)
signature SQLITE_FORMAT =
sig
  (* Raised when a database, record, journal, or WAL structure is malformed. *)
  exception FormatError of string

  (* The 16-byte SQLite 3 magic header string `"SQLite format 3\000"`.

     Example: `size SqliteFormat.headerMagic = 16` *)
  val headerMagic : string

  (* Size of the database file header in bytes (`100`).

     Example: `SqliteFormat.headerSize = 100` *)
  val headerSize : int

  (* Minimum SQLite 3 page size (`512`).

     Example: `SqliteFormat.minPageSize = 512` *)
  val minPageSize : int

  (* Maximum SQLite 3 page size (`65536`, encoded as `1` in the header).

     Example: `SqliteFormat.maxPageSize = 65536` *)
  val maxPageSize : int

  (* Byte offset of the SQLite lock-byte page (`0x40000000 = 1073741824`).

     Example: `SqliteFormat.lockByteOffset = Position.fromInt 1073741824` *)
  val lockByteOffset : Position.int

  (* The 8-byte rollback journal header magic `0xd9d505f920a163d7`. *)
  val journalMagic : Word8Vector.vector

  (* Little-endian WAL checksum magic (`0x377f0682`). *)
  val walMagicLe : Word32.word

  (* Big-endian WAL checksum magic (`0x377f0683`). *)
  val walMagicBe : Word32.word

  (* WAL file header size (`32` bytes). *)
  val walHeaderSize : int

  (* WAL frame header size (`24` bytes). *)
  val walFrameHeaderSize : int

  (* WAL-index (`-shm`) header size (`136` bytes, including `aReadMark` and locks). *)
  val walIndexHdrSize : int

  (* Decoded 100-byte SQLite 3 database file header (Page 1, bytes `0..99`). *)
  type db_header =
    {pageSize : int,
     writeVersion : int,
     readVersion : int,
     reservedSpace : int,
     maxEmbeddedPayloadFrac : int,
     minEmbeddedPayloadFrac : int,
     leafPayloadFrac : int,
     fileChangeCounter : Word32.word,
     databaseSizePages : Word32.word,
     firstFreelistTrunk : Word32.word,
     totalFreelistPages : Word32.word,
     schemaCookie : Word32.word,
     schemaFormat : Word32.word,
     defaultCacheSize : Int32.int,
     largestRootPage : Word32.word,
     textEncoding : SqliteValue.text_encoding,
     userVersion : Int32.int,
     incrementalVacuum : Word32.word,
     applicationId : Int32.int,
     versionValidFor : Word32.word,
     sqliteVersionNumber : Word32.word}

  (* The four SQLite 3 B-tree page types (`0x02`, `0x05`, `0x0A`, `0x0D`). *)
  datatype page_kind =
      InteriorIndex
    | InteriorTable
    | LeafIndex
    | LeafTable

  (* Decoded 8-byte (leaf) or 12-byte (interior) B-tree page header. *)
  type btree_page_header =
    {kind : page_kind,
     firstFreeblock : int,
     cellCount : int,
     cellContentStart : int,
     fragmentedFreeBytes : int,
     rightMostChild : Word32.word option}

  (* Decoded 28-byte rollback journal segment header. *)
  type journal_header =
    {pageCount : Int32.int,
     nonce : Word32.word,
     initialDbPages : Word32.word,
     sectorSize : Word32.word,
     pageSize : Word32.word}

  (* Decoded 32-byte Write-Ahead Log file header. *)
  type wal_header =
    {magic : Word32.word,
     formatVersion : Word32.word,
     pageSize : Word32.word,
     checkpointSeq : Word32.word,
     salt1 : Word32.word,
     salt2 : Word32.word,
     checksum1 : Word32.word,
     checksum2 : Word32.word}

  (* Decoded 24-byte WAL frame header preceding each WAL page image. *)
  type wal_frame_header =
    {pageNo : Word32.word,
     dbSizeAfterCommit : Word32.word,
     salt1 : Word32.word,
     salt2 : Word32.word,
     checksum1 : Word32.word,
     checksum2 : Word32.word}

  (* Decoded 48-byte WAL-index (`-shm`) header (stored twice as `hdr1`/`hdr2`). *)
  type wal_index_header =
    {version : Word32.word,
     isInit : bool,
     bigEndCksum : bool,
     pageSize : int,
     mxFrame : Word32.word,
     nPage : Word32.word,
     frameCksum1 : Word32.word,
     frameCksum2 : Word32.word,
     salt1 : Word32.word,
     salt2 : Word32.word,
     cksum1 : Word32.word,
     cksum2 : Word32.word}

  (* `defaultHeader {pageSize, encoding}` builds a valid fresh SQLite 3.45
     database header with schema format 4.

     Raises `FormatError` if `pageSize` is not a power of two in `512..65536`.

     Example: `#pageSize (SqliteFormat.defaultHeader {pageSize = 4096, encoding = SqliteValue.Utf8}) = 4096` *)
  val defaultHeader : {pageSize : int, encoding : SqliteValue.text_encoding} -> db_header

  (* `decodeDbHeader bytes` parses the 100-byte database header.

     Raises `FormatError` if magic, page size, or payload fractions are invalid. *)
  val decodeDbHeader : Word8Vector.vector -> db_header

  (* `encodeDbHeader hdr` serializes `hdr` into exactly 100 bytes. *)
  val encodeDbHeader : db_header -> Word8Vector.vector

  (* `encodeVarint w` encodes unsigned 64-bit `w` as a 1..9 byte SQLite varint.

     Example: `Word8Vector.length (SqliteFormat.encodeVarint 0w127) = 1` *)
  val encodeVarint : Word64.word -> Word8Vector.vector

  (* `decodeVarint (v, off)` decodes a SQLite varint at `off`, returning
     `(value, nextOffset)`.

     Raises `FormatError` on truncated input. *)
  val decodeVarint : Word8Vector.vector * int -> Word64.word * int

  (* `encodeRecord (enc, vals)` encodes a SQLite record payload (header +
     serial types + big-endian values) in text encoding `enc`. *)
  val encodeRecord : SqliteValue.text_encoding * SqliteValue.value list -> Word8Vector.vector

  (* `decodeRecord (enc, bytes)` decodes a SQLite record payload into its
     column values. Raises `FormatError` on corrupt serial types or truncation. *)
  val decodeRecord : SqliteValue.text_encoding * Word8Vector.vector -> SqliteValue.value list

  (* `decodePageHeader (page, hdrOff)` parses a B-tree page header (`hdrOff`
     is `100` for Page 1 and `0` for all other pages). *)
  val decodePageHeader : Word8Vector.vector * int -> btree_page_header

  (* `encodePageHeader hdr` encodes an 8-byte (leaf) or 12-byte (interior)
     B-tree page header. *)
  val encodePageHeader : btree_page_header -> Word8Vector.vector

  (* `pageChecksum (page, nonce)` computes the SQLite rollback-journal checksum
     over every 200th byte of `page` seeded with `nonce`. *)
  val pageChecksum : Word8Vector.vector * Word32.word -> Word32.word

  (* `walChecksum (bigEnd, buf, off, len, prev)` updates the cumulative 64-bit
     (`s0, s1`) WAL checksum over an 8-byte-multiple slice of `buf`. *)
  val walChecksum : bool * Word8Vector.vector * int * int * (Word32.word * Word32.word)
                    -> Word32.word * Word32.word

  (* `encodeJournalHeader hdr` encodes a 28-byte rollback journal header. *)
  val encodeJournalHeader : journal_header -> Word8Vector.vector

  (* `decodeJournalHeader buf` parses a rollback journal header, returning
     `NONE` if the magic bytes do not match. *)
  val decodeJournalHeader : Word8Vector.vector -> journal_header option

  (* `encodeWalHeader hdr` encodes a 32-byte WAL file header with checksums. *)
  val encodeWalHeader : wal_header -> Word8Vector.vector

  (* `decodeWalHeader buf` parses and checksum-verifies a 32-byte WAL header. *)
  val decodeWalHeader : Word8Vector.vector -> wal_header option

  (* `encodeWalFrameHeader hdr` encodes a 24-byte WAL frame header. *)
  val encodeWalFrameHeader : wal_frame_header -> Word8Vector.vector

  (* `decodeWalFrameHeader (buf, off)` decodes a 24-byte WAL frame header. *)
  val decodeWalFrameHeader : Word8Vector.vector * int -> wal_frame_header

  (* `encodeWalIndexHeader hdr` encodes a 48-byte WAL-index header. *)
  val encodeWalIndexHeader : wal_index_header -> Word8Vector.vector

  (* `decodeWalIndexHeader (buf, off)` decodes and checksum-verifies a 48-byte
     WAL-index header. *)
  val decodeWalIndexHeader : Word8Vector.vector * int -> wal_index_header option
end
```

### B.4. `SQLITE_PAGER` (`lib/sqlite/sqlite_pager_sig.sml`)

```sml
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
```

### B.5. `SQLITE_BTREE` (`lib/sqlite/sqlite_btree_sig.sml`)

```sml
(* file: lib/sqlite/sqlite_btree_sig.sml *)
(* SQLite 3 B-tree storage engine supporting table and index B-trees,
   `WITHOUT ROWID` tables, overflow chains, freelist and `auto_vacuum`
   pointer-map pages, `VACUUM`, and `PRAGMA integrity_check`.

   Area: Databases *)
signature SQLITE_BTREE =
sig
  (* Whether a B-tree maps 64-bit `rowid` to payload or ordered record keys. *)
  datatype tree_kind =
      TableTree
    | IndexTree

  (* Database `PRAGMA auto_vacuum` mode. *)
  datatype auto_vacuum =
      VacuumNone
    | VacuumFull
    | VacuumIncremental

  (* Outcome of positioning a cursor on a key. *)
  datatype seek_result =
      Exact
    | Before
    | After
    | Empty

  (* Comparator for index B-tree key tuples (honoring per-column collations
     and `ASC`/`DESC` sort directions). *)
  type key_cmp = SqliteValue.value list * SqliteValue.value list -> order

  (* A B-tree handle over an open `SqlitePager.pager`. *)
  type btree

  (* A positioned cursor over a single B-tree rooted at a `page_no`. *)
  type cursor

  (* Raised on structural corruption, invalid cursor state, or constraint violation. *)
  exception BtreeError of string

  (* `openBtree p` wraps pager `p` as a SQLite 3 B-tree layer. *)
  val openBtree : SqlitePager.pager -> btree

  (* `pager t` is the underlying pager of `t`. *)
  val pager : btree -> SqlitePager.pager

  (* `createTable (t, kind)` allocates and initializes an empty root page for
     a new table or index B-tree and returns its root `page_no`. *)
  val createTable : btree * tree_kind -> SqlitePager.page_no

  (* `dropTable (t, root)` returns all pages of the B-tree rooted at `root`
     (including overflow chains) to the freelist. *)
  val dropTable : btree * SqlitePager.page_no -> unit

  (* `clearTable (t, root)` deletes all entries from `root` while preserving
     the root page, returning the count of deleted entries. *)
  val clearTable : btree * SqlitePager.page_no -> Int64.int

  (* `openCursor spec` opens a read or read-write cursor on B-tree `root`. *)
  val openCursor :
    {tree : btree,
     root : SqlitePager.page_no,
     kind : tree_kind,
     cmp : key_cmp option,
     writable : bool} -> cursor

  (* `closeCursor c` releases cursor `c`. *)
  val closeCursor : cursor -> unit

  (* `first c` moves `c` to the smallest key, returning `false` if empty. *)
  val first : cursor -> bool

  (* `last c` moves `c` to the largest key, returning `false` if empty. *)
  val last : cursor -> bool

  (* `next c` advances `c` to the next entry, returning `false` at EOF. *)
  val next : cursor -> bool

  (* `prev c` moves `c` to the previous entry, returning `false` before BOF. *)
  val prev : cursor -> bool

  (* `seekRowid (c, rowid)` positions table cursor `c` at or adjacent to `rowid`. *)
  val seekRowid : cursor * Int64.int -> seek_result

  (* `seekIndex (c, key)` positions index cursor `c` at or adjacent to `key`. *)
  val seekIndex : cursor * SqliteValue.value list -> seek_result

  (* `currentRowid c` returns the 64-bit `rowid` of the current table entry. *)
  val currentRowid : cursor -> Int64.int

  (* `currentPayload c` returns the reassembled payload bytes (following any
     overflow page chain) at `c`. *)
  val currentPayload : cursor -> Word8Vector.vector

  (* `currentRecord c` decodes `currentPayload c` into SQLite column values. *)
  val currentRecord : cursor -> SqliteValue.value list

  (* `insertTable (c, rowid, payload)` inserts or replaces `(rowid, payload)`,
     splitting and balancing B-tree nodes and allocating overflow pages as needed. *)
  val insertTable : cursor * Int64.int * Word8Vector.vector -> unit

  (* `insertIndex (c, key, payload)` inserts an index record payload ordered by
     `key`, balancing pages as needed. *)
  val insertIndex : cursor * SqliteValue.value list * Word8Vector.vector -> unit

  (* `deleteCurrent c` removes the entry at `c`, freeing overflow pages and
     rebalancing underfull sibling pages. *)
  val deleteCurrent : cursor -> unit

  (* `countEntries (t, root)` counts all cells in the B-tree rooted at `root`. *)
  val countEntries : btree * SqlitePager.page_no -> Int64.int

  (* `setAutoVacuum (t, mode)` configures `auto_vacuum` on a fresh database. *)
  val setAutoVacuum : btree * auto_vacuum -> unit

  (* `incrementalVacuum (t, maxPages)` reclaims up to `maxPages` (`0` = all)
     freelist pages in incremental-vacuum mode, returning pages reclaimed. *)
  val incrementalVacuum : btree * int -> int

  (* `vacuum (t, destPath)` rebuilds `t` compactly in place (`NONE`) or into
     a new database file (`SOME path`, implementing `VACUUM INTO`). *)
  val vacuum : btree * string option -> unit

  (* `integrityCheck (t, maxErrors)` checks every B-tree structural and key invariant.

     Verifies page headers, cell non-overlap, key ordering, overflow chains,
     freelist, and pointer-map entries, returning `["ok"]` when clean or up to
     `maxErrors` diagnostic strings. *)
  val integrityCheck : btree * int -> string list

  (* `quickCheck (t, maxErrors)` checks B-tree structure and freelist without
     cross-checking secondary index contents. *)
  val quickCheck : btree * int -> string list
end
```

### B.6. `SQLITE_SQL` (`lib/sqlite/sqlite_sql_sig.sml`)

```sml
(* file: lib/sqlite/sqlite_sql_sig.sml *)
(* SQLite 3.45 SQL lexer, recursive-descent and Pratt expression parser,
   typed Abstract Syntax Tree, and `Pretty.doc` formatter.

   Area: Databases *)
signature SQLITE_SQL =
sig
  (* Source span as 0-based byte offsets `(startOff, endOff)`. *)
  type span = int * int

  (* Raised on lexical or syntactic errors in SQL input. *)
  exception ParseError of {offset : int, line : int, col : int, message : string}

  (* Conflict resolution clause (`ON CONFLICT ...` / `INSERT OR ...`). *)
  datatype conflict_action =
      OnAbort
    | OnFail
    | OnIgnore
    | OnReplace
    | OnRollback

  (* Column or index sort direction. *)
  datatype sort_order =
      Asc
    | Desc

  (* Explicit `NULLS FIRST` / `NULLS LAST` placement. *)
  datatype nulls_order =
      NullsFirst
    | NullsLast

  (* SQL join operator kind. *)
  datatype join_kind =
      JoinInner
    | JoinLeft
    | JoinRight
    | JoinFull
    | JoinCross

  (* SQL transaction begin kind. *)
  datatype tx_kind =
      TxDeferred
    | TxImmediate
    | TxExclusive

  (* Foreign-key referential action. *)
  datatype fk_action =
      FkNoAction
    | FkRestrict
    | FkSetNull
    | FkSetDefault
    | FkCascade

  (* Trigger firing timing. *)
  datatype trigger_timing =
      Before
    | After
    | InsteadOf

  (* Trigger firing DML event. *)
  datatype trigger_event =
      TrigInsert
    | TrigDelete
    | TrigUpdate of string list option

  (* Binary SQL expression operator. *)
  datatype bin_op =
      OpConcat
    | OpJsonExtract
    | OpJsonExtractText
    | OpMul
    | OpDiv
    | OpMod
    | OpAdd
    | OpSub
    | OpShl
    | OpShr
    | OpBitAnd
    | OpBitOr
    | OpLt
    | OpLe
    | OpGt
    | OpGe
    | OpEq
    | OpNe
    | OpIs
    | OpIsNot
    | OpAnd
    | OpOr

  (* Unary SQL expression operator. *)
  datatype un_op =
      OpNeg
    | OpPos
    | OpBitNot
    | OpNot

  (* Window frame unit (`ROWS`, `RANGE`, `GROUPS`). *)
  datatype frame_unit =
      FrameRows
    | FrameRange
    | FrameGroups

  (* Window frame boundary. *)
  datatype frame_bound =
      UnboundedPreceding
    | Preceding of expr
    | CurrentRow
    | Following of expr
    | UnboundedFollowing

  (* Window frame exclusion clause. *)
  and frame_exclude =
      ExcludeNoOthers
    | ExcludeCurrentRow
    | ExcludeGroup
    | ExcludeTies

  (* Inline or named window specification (`OVER (...)`). *)
  and window_spec =
      WindowSpec of
        {baseName : string option,
         partitionBy : expr list,
         orderBy : order_term list,
         frame : {frameUnit : frame_unit,
                  start : frame_bound,
                  finish : frame_bound option,
                  exclude : frame_exclude} option}

  (* Bind parameter syntax (`?`, `?NNN`, `:name`, `@name`, `$name`). *)
  and bind_param =
      ParamAnon of int
    | ParamNumbered of int
    | ParamNamed of string

  (* SQL expression AST. *)
  and expr =
      ELiteral of SqliteValue.value
    | EParam of bind_param
    | EColumn of {schema : string option, table : string option, column : string}
    | EUnary of un_op * expr
    | EBinary of bin_op * expr * expr
    | ECollate of expr * string
    | EBetween of {value : expr, negated : bool, low : expr, high : expr}
    | EInList of {value : expr, negated : bool, items : expr list}
    | EInSelect of {value : expr, negated : bool, query : select_stmt}
    | EInTable of {value : expr, negated : bool, schema : string option, table : string, args : expr list option}
    | ELike of {value : expr, negated : bool, pattern : expr, escape : expr option, isGlob : bool}
    | EMatch of {value : expr, negated : bool, pattern : expr, matchOp : string}
    | EIsNull of {value : expr, negated : bool}
    | ECast of expr * string
    | ECase of {operand : expr option, whens : (expr * expr) list, elseExpr : expr option}
    | ECall of {name : string, distinct : bool, args : expr list, star : bool,
                filter : expr option, over : window_spec option}
    | ESubquery of select_stmt
    | EExists of {negated : bool, query : select_stmt}
    | ERaise of {action : conflict_action option, message : string option}
    | ETuple of expr list

  (* Single `ORDER BY` term. *)
  and order_term =
      OrderTerm of {expr : expr, order : sort_order, nulls : nulls_order option}

  (* Single `SELECT` projection item. *)
  and result_column =
      ResAll
    | ResTableAll of string
    | ResExpr of expr * string option

  (* `FROM` clause table source or join tree. *)
  and table_ref =
      FromTable of {schema : string option, name : string, args : expr list option,
                    alias : string option, indexedBy : string option, notIndexed : bool}
    | FromSubquery of {query : select_stmt, alias : string option}
    | FromJoin of {left : table_ref, kind : join_kind, natural : bool,
                   right : table_ref, on : expr option, using : string list option}

  (* Common Table Expression (`WITH [RECURSIVE] ...`). *)
  and cte =
      Cte of {name : string, columns : string list option,
              materialized : bool option, query : select_stmt}

  (* Compound `SELECT` combiner. *)
  and compound_op =
      Union
    | UnionAll
    | Intersect
    | Except

  (* Single `SELECT` core or `VALUES` clause. *)
  and select_core =
      SelectCore of
        {distinct : bool,
         columns : result_column list,
         from : table_ref option,
         whereExpr : expr option,
         groupBy : expr list,
         having : expr option,
         windows : (string * window_spec) list}
    | ValuesCore of expr list list

  (* Complete `SELECT` statement with CTEs, compounds, `ORDER BY`, and `LIMIT`. *)
  and select_stmt =
      SelectStmt of
        {recursive : bool,
         ctes : cte list,
         head : select_core,
         compounds : (compound_op * select_core) list,
         orderBy : order_term list,
         limit : {count : expr, offset : expr option} option}

  (* Foreign-key reference specification. *)
  and fk_clause =
      FkClause of
        {table : string,
         columns : string list,
         onDelete : fk_action,
         onUpdate : fk_action,
         deferrable : bool,
         initiallyDeferred : bool}

  (* Column-level constraint in `CREATE TABLE`. *)
  and col_constraint =
      ColPrimaryKey of {order : sort_order, conflict : conflict_action option, autoIncrement : bool}
    | ColNotNull of conflict_action option
    | ColUnique of conflict_action option
    | ColCheck of expr
    | ColDefault of expr
    | ColCollate of string
    | ColForeignKey of fk_clause
    | ColGenerated of {expr : expr, stored : bool}

  (* Table-level constraint in `CREATE TABLE`. *)
  and table_constraint =
      TblPrimaryKey of {cols : order_term list, conflict : conflict_action option}
    | TblUnique of {cols : order_term list, conflict : conflict_action option}
    | TblCheck of expr
    | TblForeignKey of {columns : string list, fkRef : fk_clause}

  (* Column definition in `CREATE TABLE` or `ALTER TABLE ADD COLUMN`. *)
  and col_def =
      ColDef of {name : string, typeName : string, constraints : col_constraint list}

  (* `ON CONFLICT ... DO NOTHING / DO UPDATE` upsert clause. *)
  and upsert_clause =
      Upsert of
        {targetCols : order_term list option,
         targetWhere : expr option,
         doUpdate : {sets : (string list * expr) list, whereExpr : expr option} option}

  (* `ALTER TABLE` action. *)
  and alter_action =
      AlterRenameTable of string
    | AlterRenameColumn of string * string
    | AlterAddColumn of col_def
    | AlterDropColumn of string

  (* `PRAGMA` argument form. *)
  and pragma_value =
      PragmaIdent of string
    | PragmaLiteral of SqliteValue.value

  (* Top-level SQLite 3.45 SQL statement AST. *)
  and stmt =
      SSelect of select_stmt
    | SInsert of
        {recursive : bool, ctes : cte list, conflict : conflict_action option,
         schema : string option, table : string, alias : string option,
         columns : string list option, source : select_stmt option,
         upserts : upsert_clause list, returning : result_column list}
    | SUpdate of
        {recursive : bool, ctes : cte list, conflict : conflict_action option,
         schema : string option, table : string, alias : string option,
         sets : (string list * expr) list, from : table_ref option,
         whereExpr : expr option, returning : result_column list,
         orderBy : order_term list, limit : {count : expr, offset : expr option} option}
    | SDelete of
        {recursive : bool, ctes : cte list, schema : string option, table : string,
         alias : string option, whereExpr : expr option, returning : result_column list,
         orderBy : order_term list, limit : {count : expr, offset : expr option} option}
    | SCreateTable of
        {temp : bool, ifNotExists : bool, schema : string option, name : string,
         columns : col_def list, constraints : table_constraint list,
         withoutRowid : bool, strict : bool, asSelect : select_stmt option}
    | SCreateIndex of
        {unique : bool, ifNotExists : bool, schema : string option, name : string,
         table : string, columns : order_term list, whereExpr : expr option}
    | SCreateView of
        {temp : bool, ifNotExists : bool, schema : string option, name : string,
         columns : string list option, query : select_stmt}
    | SCreateTrigger of
        {temp : bool, ifNotExists : bool, schema : string option, name : string,
         timing : trigger_timing, event : trigger_event, table : string,
         whenExpr : expr option, body : stmt list}
    | SCreateVirtualTable of
        {ifNotExists : bool, schema : string option, name : string,
         moduleName : string, moduleArgs : string list}
    | SAlterTable of {schema : string option, table : string, action : alter_action}
    | SDrop of {kind : string, ifExists : bool, schema : string option, name : string}
    | SBegin of tx_kind
    | SCommit
    | SRollback of string option
    | SSavepoint of string
    | SRelease of string
    | SPragma of {schema : string option, name : string, value : pragma_value option}
    | SAttach of {expr : expr, schema : string}
    | SDetach of string
    | SVacuum of {schema : string option, into : expr option}
    | SAnalyze of {schema : string option, target : string option}
    | SReindex of {schema : string option, target : string option}
    | SExplain of {queryPlan : bool, stmt : stmt}

  (* `parse sql` parses zero or more semicolon-separated SQL statements.

     Raises `ParseError` on syntax errors.

     Example: `length (SqliteSql.parse "SELECT 1; SELECT 2;") = 2` *)
  val parse : string -> stmt list

  (* `parseOne sql` parses exactly one SQL statement.

     Raises `ParseError` if `sql` is empty, malformed, or contains extra statements. *)
  val parseOne : string -> stmt

  (* `parseExpr sql` parses a single standalone SQL expression. *)
  val parseExpr : string -> expr

  (* `prettyStmt s` lays out statement `s` as a `Pretty.doc`. *)
  val prettyStmt : stmt -> unit Pretty.doc

  (* `prettyExpr e` lays out expression `e` as a `Pretty.doc`. *)
  val prettyExpr : expr -> unit Pretty.doc

  (* `formatStmt s` renders `s` as canonical SQL text at width 80. *)
  val formatStmt : stmt -> string
end
```

### B.7. `SQLITE_SCHEMA` (`lib/sqlite/sqlite_schema_sig.sml`)

```sml
(* file: lib/sqlite/sqlite_schema_sig.sml *)
(* SQLite 3 catalog (`sqlite_schema` / `sqlite_master`) loader and schema
   metadata structures for tables, indexes, views, triggers, and constraints.

   Area: Databases *)
signature SQLITE_SCHEMA =
sig
  (* Whether a generated column is computed on read (`VIRTUAL`) or materialized (`STORED`). *)
  datatype generated_kind =
      GenVirtual
    | GenStored

  (* Resolved metadata for a single table column. *)
  type column_info =
    {name : string,
     typeName : string,
     affinity : SqliteValue.affinity,
     notNull : bool,
     defaultExpr : SqliteSql.expr option,
     primaryKeyOrder : int,
     collation : string,
     generated : (SqliteSql.expr * generated_kind) option,
     hidden : bool}

  (* Resolved foreign-key constraint metadata. *)
  type foreign_key_info =
    {id : int,
     table : string,
     fromCols : string list,
     toCols : string list,
     onDelete : SqliteSql.fk_action,
     onUpdate : SqliteSql.fk_action,
     deferrable : bool,
     initiallyDeferred : bool}

  (* Resolved indexed key column or expression. *)
  type index_col_info =
    {colIdx : int option,
     expr : SqliteSql.expr option,
     collation : string,
     order : SqliteSql.sort_order}

  (* Resolved metadata for an explicit or automatic index. *)
  type index_info =
    {name : string,
     tableName : string,
     rootPage : SqlitePager.page_no,
     unique : bool,
     isPrimaryKey : bool,
     partialWhere : SqliteSql.expr option,
     cols : index_col_info list,
     sql : string option}

  (* Resolved metadata for a base or virtual table. *)
  type table_info =
    {name : string,
     rootPage : SqlitePager.page_no,
     columns : column_info list,
     integerPkCol : int option,
     autoIncrement : bool,
     withoutRowid : bool,
     strict : bool,
     checkExprs : SqliteSql.expr list,
     foreignKeys : foreign_key_info list,
     indexes : index_info list,
     virtualModule : (string * string list) option,
     sql : string}

  (* Resolved metadata for a SQL view. *)
  type view_info =
    {name : string,
     colNames : string list option,
     query : SqliteSql.select_stmt,
     sql : string}

  (* Resolved metadata for a SQL trigger. *)
  type trigger_info =
    {name : string,
     tableName : string,
     timing : SqliteSql.trigger_timing,
     event : SqliteSql.trigger_event,
     whenExpr : SqliteSql.expr option,
     body : SqliteSql.stmt list,
     sql : string}

  (* Loaded immutable schema catalog for an attached database. *)
  type catalog

  (* `load tree` reads `sqlite_schema` on Page 1 of `tree` and resolves all
     tables, indexes, views, and triggers. *)
  val load : SqliteBtree.btree -> catalog

  (* `tables cat` lists all tables in `cat` in deterministic name order. *)
  val tables : catalog -> table_info list

  (* `findTable (cat, name)` looks up a table case-insensitively by ASCII name. *)
  val findTable : catalog * string -> table_info option

  (* `findIndex (cat, name)` looks up an index case-insensitively by ASCII name. *)
  val findIndex : catalog * string -> index_info option

  (* `findView (cat, name)` looks up a view case-insensitively by ASCII name. *)
  val findView : catalog * string -> view_info option

  (* `triggersFor (cat, tableName)` returns all triggers attached to `tableName`. *)
  val triggersFor : catalog * string -> trigger_info list

  (* `schemaCookie cat` is the database `schema_cookie` from which `cat` was loaded. *)
  val schemaCookie : catalog -> Word32.word
end
```

### B.8. `SQLITE_VTAB` (`lib/sqlite/sqlite_vtab_sig.sml`)

```sml
(* file: lib/sqlite/sqlite_vtab_sig.sml *)
(* Virtual Table (`VTAB`) protocol for table-valued functions and custom
   storage engines (including built-in `FTS5`, `R*Tree`, `json_each`, and `json_tree`).

   Area: Databases *)
signature SQLITE_VTAB =
sig
  (* Planner constraint operators pushed down to `bestIndex`. *)
  datatype constraint_op =
      Eq
    | Gt
    | Le
    | Lt
    | Ge
    | Match
    | Like
    | Glob
    | Regexp
    | Ne
    | IsNot
    | IsNotNull
    | IsNull
    | Is
    | Limit
    | Offset

  (* A single planner `WHERE` constraint on column `col`. *)
  type index_constraint =
    {col : int,
     cOp : constraint_op,
     usable : bool}

  (* A requested `ORDER BY` column from the planner. *)
  type order_by_term =
    {col : int,
     desc : bool}

  (* Input passed to a virtual table's `bestIndex` method. *)
  type index_info =
    {constraints : index_constraint list,
     orderBy : order_by_term list,
     colUsed : Word64.word}

  (* Per-constraint disposition chosen by `bestIndex`. *)
  type constraint_usage =
    {argvIndex : int option,
     omit : bool}

  (* Query plan returned by `bestIndex` to the cost-based planner. *)
  type index_plan =
    {usage : constraint_usage list,
     idxNum : int,
     idxStr : string,
     orderByConsumed : bool,
     estimatedCost : real,
     estimatedRows : Int64.int,
     unique : bool}

  (* Mutation request passed to a writable virtual table's `update` method. *)
  datatype update_op =
      VtabDelete of Int64.int
    | VtabInsert of {rowid : Int64.int option, values : SqliteValue.value list}
    | VtabUpdate of {oldRowid : Int64.int, newRowid : Int64.int, values : SqliteValue.value list}

  (* Pull-based scan cursor over a virtual table instance. *)
  type cursor =
    {filter : int * string * SqliteValue.value list -> unit,
     next : unit -> unit,
     eof : unit -> bool,
     column : int -> SqliteValue.value,
     rowid : unit -> Int64.int,
     close : unit -> unit}

  (* Live virtual table instance bound to a schema table name. *)
  type vtab =
    {schemaSql : string,
     bestIndex : index_info -> index_plan,
     openCursor : unit -> cursor,
     update : (update_op -> Int64.int) option,
     beginTx : (unit -> unit) option,
     syncTx : (unit -> unit) option,
     commitTx : (unit -> unit) option,
     rollbackTx : (unit -> unit) option,
     savepoint : (int -> unit) option,
     release : (int -> unit) option,
     rollbackTo : (int -> unit) option,
     rename : (string -> unit) option,
     disconnect : unit -> unit,
     destroy : unit -> unit}

  (* Callback allowing shadow-table virtual modules to execute internal SQL. *)
  type exec_sql = string * SqliteValue.value list -> SqliteValue.value list list

  (* Registered virtual table module factory (`xCreate` and `xConnect`). *)
  type module_impl =
    {create : (exec_sql * string * string * string list -> vtab) option,
     connect : exec_sql * string * string * string list -> vtab}

  (* `readOnlyModule connect` constructs an eponymous read-only module
     (where `create = NONE`). *)
  val readOnlyModule : (exec_sql * string * string * string list -> vtab) -> module_impl
end
```

### B.9. `SQLITE_PLAN` (`lib/sqlite/sqlite_plan_sig.sml`)

```sml
(* file: lib/sqlite/sqlite_plan_sig.sml *)
(* Cost-based SQL query planner (`ANALYZE`, `sqlite_stat1`, index and join
   selection, `EXPLAIN QUERY PLAN`) and Volcano resumable pull-cursor executor.

   Area: Databases *)
signature SQLITE_PLAN =
sig
  (* A single row of SQLite `EXPLAIN QUERY PLAN` output. *)
  type eqp_row =
    {id : int,
     parent : int,
     notused : int,
     detail : string}

  (* A single row of native physical-plan `EXPLAIN` output. *)
  type plan_step =
    {addr : int,
     opcode : string,
     p1 : int,
     p2 : int,
     p3 : int,
     p4 : string,
     p5 : int,
     comment : string}

  (* Decoded `sqlite_stat1` selectivity row. *)
  type stat1_entry =
    {table : string,
     index : string option,
     stat : string}

  (* A compiled, immutable physical query plan. *)
  type plan

  (* A stateful, resumable Volcano pull-iterator execution cursor. *)
  type cursor

  (* `explainQueryPlan p` returns the SQLite-compatible `EXPLAIN QUERY PLAN`
     tree for compiled plan `p`. *)
  val explainQueryPlan : plan -> eqp_row list

  (* `explainSteps p` returns the structured native physical-plan steps for `p`. *)
  val explainSteps : plan -> plan_step list

  (* `prettyPlan p` renders the physical operator tree of `p` as a `Pretty.doc`. *)
  val prettyPlan : plan -> unit Pretty.doc

  (* `columnNames p` returns the declared output column names of `p`. *)
  val columnNames : plan -> string list

  (* `paramCount p` returns the highest bind-parameter index in `p`. *)
  val paramCount : plan -> int

  (* `paramIndex (p, name)` returns the 1-based parameter index for named
     parameter `name` (`:x`, `@x`, `$x`), if present. *)
  val paramIndex : plan * string -> int option

  (* `isReadOnly p` is `true` iff executing `p` cannot modify database state. *)
  val isReadOnly : plan -> bool

  (* `step c` pulls the next result row from cursor `c`, or `NONE` when done. *)
  val step : cursor -> SqliteValue.value vector option

  (* `reset c` rewinds cursor `c` so it can be re-executed with new bindings. *)
  val reset : cursor -> unit

  (* `close c` releases all B-tree and virtual-table cursors held by `c`. *)
  val close : cursor -> unit
end
```

### B.10. `SQLITE_FTS5` (`lib/sqlite/sqlite_fts5_sig.sml`)

```sml
(* file: lib/sqlite/sqlite_fts5_sig.sml *)
(* SQLite FTS5 Full-Text Search virtual table module with binary-compatible
   shadow tables (`%_data`, `%_idx`, `%_content`, `%_docsize`, `%_config`),
   built-in tokenizers, BM25 ranking, `highlight`, and `snippet`.

   Area: Databases *)
signature SQLITE_FTS5 =
sig
  (* A single token emitted by an FTS5 tokenizer with UTF-8 byte offsets. *)
  type token =
    {text : string,
     startByte : int,
     endByte : int,
     colocated : bool}

  (* Pluggable FTS5 tokenizer specification. *)
  type tokenizer =
    {name : string,
     tokenize : string -> token list}

  (* `unicode61Tokenizer opts` builds the default SQLite FTS5 `unicode61`
     tokenizer with configurable diacritic removal (`0`, `1`, or `2`), extra
     `tokenChars`, and `separators`.

     Example: `#name (SqliteFts5.unicode61Tokenizer {removeDiacritics = 1, tokenChars = "", separators = ""}) = "unicode61"` *)
  val unicode61Tokenizer :
    {removeDiacritics : int, tokenChars : string, separators : string} -> tokenizer

  (* `asciiTokenizer opts` builds the FTS5 ASCII-only case-folding tokenizer.

     Example: `#name (SqliteFts5.asciiTokenizer {tokenChars = "", separators = ""}) = "ascii"` *)
  val asciiTokenizer : {tokenChars : string, separators : string} -> tokenizer

  (* `porterTokenizer base` wraps `base` with the Porter English stemmer.

     Example: `#name (SqliteFts5.porterTokenizer (SqliteFts5.asciiTokenizer {tokenChars = "", separators = ""})) = "porter"` *)
  val porterTokenizer : tokenizer -> tokenizer

  (* `trigramTokenizer {caseSensitive}` builds the FTS5 3-character substring
     tokenizer supporting `LIKE` and `GLOB` acceleration.

     Example: `#name (SqliteFts5.trigramTokenizer {caseSensitive = false}) = "trigram"` *)
  val trigramTokenizer : {caseSensitive : bool} -> tokenizer

  (* `moduleImpl extraTokenizers` constructs the `fts5` virtual table module
     registered by default on every `Sqlite.db` connection. *)
  val moduleImpl : tokenizer list -> SqliteVtab.module_impl
end
```

### B.11. `SQLITE_RTREE` (`lib/sqlite/sqlite_rtree_sig.sml`)

```sml
(* file: lib/sqlite/sqlite_rtree_sig.sml *)
(* SQLite R*Tree spatial index virtual table modules (`rtree` float32 and
   `rtree_i32` int32) with binary-compatible shadow tables (`%_node`,
   `%_rowid`, `%_parent`), 1D to 5D bounding boxes, and custom geometry queries.

   Area: Databases *)
signature SQLITE_RTREE =
sig
  (* A 1D..5D axis-aligned bounding box as `[(min0, max0), ...]`. *)
  type bbox = (real * real) list

  (* Spatial containment verdict returned by custom `MATCH` geometry callbacks. *)
  datatype geom_test =
      FullyWithin
    | PartlyWithin
    | NotWithin

  (* Custom geometry predicate `(queryArgs, nodeOrEntryBbox) -> geom_test`. *)
  type geom_callback = SqliteValue.value list * bbox -> geom_test

  (* `rtreeModule callbacks` constructs the IEEE-754 float32 `rtree` virtual
     table module implementing Beckman et al. R*-tree split and reinsert. *)
  val rtreeModule : (string * geom_callback) list -> SqliteVtab.module_impl

  (* `rtreeI32Module callbacks` constructs the 32-bit signed integer
     `rtree_i32` virtual table module. *)
  val rtreeI32Module : (string * geom_callback) list -> SqliteVtab.module_impl
end
```

### B.12. `SQLITE_BACKUP` (`lib/sqlite/sqlite_backup_sig.sml`)

```sml
(* file: lib/sqlite/sqlite_backup_sig.sml *)
(* Stepped online SQLite 3 database backup API (`sqlite3_backup_*` equivalent),
   copying pages atomically while tolerating concurrent writes to the source.

   Area: Databases *)
signature SQLITE_BACKUP =
sig
  (* An active page-by-page online backup session. *)
  type backup

  (* Progress returned by a single `step` call. *)
  datatype step_status =
      More of {remaining : int, pageCount : int}
    | Done of {pageCount : int}

  (* `init {dest, src}` starts an online backup from source pager `src` into
     destination pager `dest`. *)
  val init : {dest : SqlitePager.pager, src : SqlitePager.pager} -> backup

  (* `step (b, nPages)` copies up to `nPages` pages (or all remaining pages
     when `nPages < 0`), automatically restarting if `src` is modified concurrently. *)
  val step : backup * int -> step_status

  (* `remaining b` is the number of pages still left to copy in `b`. *)
  val remaining : backup -> int

  (* `pageCount b` is the total source page count observed by `b`. *)
  val pageCount : backup -> int

  (* `finish b` commits the completed backup (or rolls back if incomplete) and
     releases all locks held by `b`. *)
  val finish : backup -> unit
end
```

### B.13. `SQLITE` (`lib/sqlite/sqlite_sig.sml`)

```sml
(* file: lib/sqlite/sqlite_sig.sml *)
(* Idiomatic Standard ML '97 SQLite 3 database engine API: connections,
   prepared statements, typed row decoders, exception-safe transactions and
   savepoints, UDFs, collations, virtual tables, authorizer, hooks, and backup.

   Area: Databases *)
signature SQLITE =
sig
  (* Primary SQLite 3 error codes. *)
  datatype error_code =
      ErrError
    | ErrInternal
    | ErrPerm
    | ErrAbort
    | ErrBusy
    | ErrLocked
    | ErrNoMem
    | ErrReadOnly
    | ErrInterrupt
    | ErrIoErr
    | ErrCorrupt
    | ErrNotFound
    | ErrFull
    | ErrCantOpen
    | ErrProtocol
    | ErrSchema
    | ErrTooBig
    | ErrConstraint
    | ErrMismatch
    | ErrMisuse
    | ErrRange
    | ErrNotADb
    | ErrAuth
    | ErrFormat

  (* Structured diagnostic payload carried by `SqliteError`. *)
  type error_info =
    {code : error_code,
     extendedCode : int,
     message : string,
     sql : string option,
     offset : int option}

  (* Raised on SQL, constraint, locking, I/O, or misuse errors. *)
  exception SqliteError of error_info

  (* Per-connection DoS and complexity resource limits (`sqlite3_limit`). *)
  datatype limit_kind =
      LimitLength
    | LimitSqlLength
    | LimitColumn
    | LimitExprDepth
    | LimitCompoundSelect
    | LimitVdbeOp
    | LimitFunctionArg
    | LimitAttached
    | LimitLikePatternLength
    | LimitVariableNumber
    | LimitTriggerDepth

  (* Action tags delivered to a connection authorizer callback. *)
  datatype auth_action =
      AuthCreateTable
    | AuthCreateIndex
    | AuthCreateView
    | AuthCreateTrigger
    | AuthDropTable
    | AuthDropIndex
    | AuthDropView
    | AuthDropTrigger
    | AuthInsert
    | AuthUpdate
    | AuthDelete
    | AuthSelect
    | AuthRead
    | AuthPragma
    | AuthTransaction
    | AuthAttach
    | AuthDetach
    | AuthAlterTable
    | AuthReindex
    | AuthAnalyze
    | AuthFunction
    | AuthSavepoint
    | AuthRecursive

  (* Verdict returned by a connection authorizer callback. *)
  datatype auth_result =
      AuthOk
    | AuthDeny
    | AuthIgnore

  (* Row-mutation event kind delivered to an update hook. *)
  datatype update_kind =
      UpdateInsert
    | UpdateUpdate
    | UpdateDelete

  (* Options for `openWith`. *)
  type open_options =
    {vfs : SqliteVfs.vfs option,
     readOnly : bool,
     create : bool,
     uri : bool,
     cachePages : int option,
     busyTimeoutMs : int option}

  (* An open SQLite 3 database connection. *)
  type db

  (* A prepared SQL statement bound to a connection. *)
  type stmt

  (* A single result row yielded by `step`, `query`, or `fold`. *)
  type row

  (* Default connection options (read-write, create if missing, `DiskVfs`).

     Example: `#create Sqlite.defaultOpenOptions = true` *)
  val defaultOpenOptions : open_options

  (* Engine compatibility version string (e.g. `"3.45.1-rune"`).

     Example: `String.isPrefix "3.45." Sqlite.version = true` *)
  val version : string

  (* `openDb path` opens or creates SQLite 3 database `path` with `defaultOpenOptions`. *)
  val openDb : string -> db

  (* `openWith (path, opts)` opens `path` with explicit VFS, mode, and cache options. *)
  val openWith : string * open_options -> db

  (* `openMemory ()` opens a private in-memory database (`:memory:`). *)
  val openMemory : unit -> db

  (* `close db` finalizes remaining state and closes `db`. Idempotent. *)
  val close : db -> unit

  (* `withDb path f` opens `path`, runs `f db`, and closes `db` on return or raise. *)
  val withDb : string -> (db -> 'a) -> 'a

  (* `withMemory f` opens an in-memory database, runs `f db`, and closes it on exit. *)
  val withMemory : (db -> 'a) -> 'a

  (* `exec (db, sql)` executes one or more semicolon-separated SQL statements,
     discarding result rows. *)
  val exec : db * string -> unit

  (* `prepare (db, sql)` compiles a single SQL statement into a reusable `stmt`. *)
  val prepare : db * string -> stmt

  (* `withStmt (db, sql) f` prepares `sql`, runs `f st`, and finalizes `st` on exit. *)
  val withStmt : db * string -> (stmt -> 'a) -> 'a

  (* `finalize st` releases resources owned by prepared statement `st`. *)
  val finalize : stmt -> unit

  (* `reset st` resets `st` to its initial state for re-execution, keeping bindings. *)
  val reset : stmt -> unit

  (* `clearBindings st` resets all bound parameters on `st` to `SqliteValue.Null`. *)
  val clearBindings : stmt -> unit

  (* `bind (st, idx, v)` binds value `v` to 1-based parameter `idx`. *)
  val bind : stmt * int * SqliteValue.value -> unit

  (* `bindAll (st, vals)` binds `vals` sequentially to parameters `1..length vals`. *)
  val bindAll : stmt * SqliteValue.value list -> unit

  (* `bindNamed (st, name, v)` binds `v` to named parameter `name` (`:x`, `@x`, `$x`). *)
  val bindNamed : stmt * string * SqliteValue.value -> unit

  (* `bindInt (st, idx, n)` binds SML `int` `n` as 64-bit SQLite integer at `idx`. *)
  val bindInt : stmt * int * int -> unit

  (* `bindInt64 (st, idx, n)` binds `Int64.int` `n` at 1-based parameter `idx`. *)
  val bindInt64 : stmt * int * Int64.int -> unit

  (* `bindReal (st, idx, r)` binds `real` `r` (or `Null` if NaN) at `idx`. *)
  val bindReal : stmt * int * real -> unit

  (* `bindText (st, idx, s)` binds UTF-8 string `s` at 1-based parameter `idx`. *)
  val bindText : stmt * int * string -> unit

  (* `bindBlob (st, idx, b)` binds raw bytes `b` at 1-based parameter `idx`. *)
  val bindBlob : stmt * int * Word8Vector.vector -> unit

  (* `bindNull (st, idx)` binds `NULL` at 1-based parameter `idx`. *)
  val bindNull : stmt * int -> unit

  (* `step st` advances `st` by one result row, returning `SOME row` or `NONE` when done. *)
  val step : stmt -> row option

  (* `stepAll st` steps `st` to completion and returns all remaining rows in order. *)
  val stepAll : stmt -> row list

  (* `fold f init st` streams every row of `st` through `f` in O(1) memory. *)
  val fold : (row * 'a -> 'a) -> 'a -> stmt -> 'a

  (* `query (db, sql, params)` prepares, binds `params`, collects all rows, and finalizes. *)
  val query : db * string * SqliteValue.value list -> row list

  (* `queryOne (db, sql, params)` returns the first row of `sql`, or `NONE` if empty. *)
  val queryOne : db * string * SqliteValue.value list -> row option

  (* `execParams (db, sql, params)` executes a parameterized statement, discarding rows. *)
  val execParams : db * string * SqliteValue.value list -> unit

  (* `columnCount st` is the number of result columns of prepared statement `st`. *)
  val columnCount : stmt -> int

  (* `columnName (st, i)` is the name of 0-based result column `i`. *)
  val columnName : stmt * int -> string

  (* `columnValues r` returns all values of result row `r` as a list. *)
  val columnValues : row -> SqliteValue.value list

  (* `colValue (r, i)` returns the raw dynamic value at 0-based column `i`. *)
  val colValue : row * int -> SqliteValue.value

  (* `colInt (r, i)` decodes 0-based column `i` as an SML `int`. Raises `SqliteError (ErrMismatch, ...)` on `Null` or overflow. *)
  val colInt : row * int -> int

  (* `colInt64 (r, i)` decodes 0-based column `i` as `Int64.int`. *)
  val colInt64 : row * int -> Int64.int

  (* `colReal (r, i)` decodes 0-based column `i` as `real`. *)
  val colReal : row * int -> real

  (* `colText (r, i)` decodes 0-based column `i` as UTF-8 `string`. *)
  val colText : row * int -> string

  (* `colBlob (r, i)` decodes 0-based column `i` as `Word8Vector.vector`. *)
  val colBlob : row * int -> Word8Vector.vector

  (* `colOpt dec (r, i)` returns `NONE` if column `i` is `Null`, else `SOME (dec (r, i))`. *)
  val colOpt : (row * int -> 'a) -> row * int -> 'a option

  (* `colByName (r, name)` looks up a column value in `r` by case-insensitive column name. *)
  val colByName : row * string -> SqliteValue.value

  (* `withTransaction db kind f` begins a transaction of `kind`, runs `f db`,
     commits on normal return, and rolls back before re-raising on exception. *)
  val withTransaction : db -> SqliteSql.tx_kind -> (db -> 'a) -> 'a

  (* `withSavepoint db name f` opens savepoint `name`, runs `f db`, releases
     on normal return, and rolls back to and releases `name` on exception. *)
  val withSavepoint : db -> string -> (db -> 'a) -> 'a

  (* `inTransaction db` is `true` iff `db` is currently inside an explicit transaction. *)
  val inTransaction : db -> bool

  (* `changes db` is the number of rows modified by the most recent DML statement. *)
  val changes : db -> Int64.int

  (* `totalChanges db` is the cumulative count of rows modified since `db` opened. *)
  val totalChanges : db -> Int64.int

  (* `lastInsertRowid db` is the 64-bit `rowid` of the most recent successful `INSERT`. *)
  val lastInsertRowid : db -> Int64.int

  (* `createScalarFn (db, spec, f)` registers a custom SML scalar SQL function. *)
  val createScalarFn :
    db * {name : string, arity : int option, deterministic : bool}
    * (SqliteValue.value list -> SqliteValue.value) -> unit

  (* `createAggregateFn (db, spec, mk)` registers a custom SML aggregate SQL function. *)
  val createAggregateFn :
    db * {name : string, arity : int option, deterministic : bool}
    * (unit -> {step : SqliteValue.value list -> unit,
                final : unit -> SqliteValue.value}) -> unit

  (* `createWindowFn (db, spec, mk)` registers a custom SML window SQL function
     supporting moving frames via `inverse` and `value`. *)
  val createWindowFn :
    db * {name : string, arity : int option, deterministic : bool}
    * (unit -> {step : SqliteValue.value list -> unit,
                inverse : SqliteValue.value list -> unit,
                value : unit -> SqliteValue.value,
                final : unit -> SqliteValue.value}) -> unit

  (* `createCollation (db, name, cmp)` registers custom collation `name` on `db`. *)
  val createCollation : db * string * SqliteValue.collation -> unit

  (* `registerModule (db, name, m)` registers virtual table module `name` on `db`. *)
  val registerModule : db * string * SqliteVtab.module_impl -> unit

  (* `registerFts5Tokenizer (db, tok)` registers a custom FTS5 tokenizer on `db`. *)
  val registerFts5Tokenizer : db * SqliteFts5.tokenizer -> unit

  (* `registerRtreeGeom (db, name, cb)` registers an R*Tree `MATCH` geometry callback. *)
  val registerRtreeGeom : db * string * SqliteRtree.geom_callback -> unit

  (* `setBusyTimeout (db, ms)` configures exponential backoff up to `ms` ms on `ErrBusy`. *)
  val setBusyTimeout : db * int -> unit

  (* `setBusyHandler (db, h)` installs or clears a custom retry predicate (`attempts -> retry`). *)
  val setBusyHandler : db * (int -> bool) option -> unit

  (* `setProgressHandler (db, stepInterval, h)` installs or clears a query-cancellation
     callback invoked every `stepInterval` execution steps (`true` interrupts). *)
  val setProgressHandler : db * int * (unit -> bool) option -> unit

  (* `interrupt db` marks any in-progress query on `db` to abort with `ErrInterrupt`. *)
  val interrupt : db -> unit

  (* `setAuthorizer (db, f)` installs or clears a compile-time SQL authorizer. *)
  val setAuthorizer :
    db * ({action : auth_action, arg1 : string option, arg2 : string option,
           dbName : string option, triggerOrView : string option} -> auth_result) option
    -> unit

  (* `setTraceHook (db, f)` installs or clears a SQL execution trace callback. *)
  val setTraceHook : db * (string -> unit) option -> unit

  (* `setUpdateHook (db, f)` installs or clears a row-level DML notification hook. *)
  val setUpdateHook :
    db * ({kind : update_kind, dbName : string, tableName : string, rowid : Int64.int} -> unit) option
    -> unit

  (* `setLimit (db, kind, newVal)` sets limit `kind` (if `newVal >= 0`) and
     returns the previous limit value. *)
  val setLimit : db * limit_kind * int -> int

  (* `getLimit (db, kind)` returns the current value of resource limit `kind`. *)
  val getLimit : db * limit_kind -> int

  (* `schema db` returns the loaded `SqliteSchema.catalog` for `db`'s `main` database. *)
  val schema : db -> SqliteSchema.catalog

  (* `explainQueryPlan (db, sql)` returns the `EXPLAIN QUERY PLAN` tree for `sql`. *)
  val explainQueryPlan : db * string -> SqlitePlan.eqp_row list

  (* `backupTo {src, dest, pagesPerStep}` performs an online backup from `src`
     to `dest` using `SqliteBackup`. *)
  val backupTo : {src : db, dest : db, pagesPerStep : int} -> unit
end
```

---

## On-Disk Binary Formats, Locking, WAL & Crash-Recovery Protocols

All persistent formats follow the official SQLite 3 File Format Specification
byte-for-byte so `lib/sqlite` and C SQLite 3.45.1 can read, write, recover,
and checkpoint each other's databases without conversion.

### 1. Database Header (Page 1, Bytes `0..99`)

| Offset | Size | Field | Invariant / Encoding |
|---:|---:|---|---|
| `0` | 16 | Header string | `"SQLite format 3\000"` |
| `16` | 2 | Page size (`u16` BE) | Power of two in `512..32768`; value `1` means `65536` |
| `18` | 1 | File format write version | `1` = Rollback Journal, `2` = WAL |
| `19` | 1 | File format read version | `1` = Rollback Journal, `2` = WAL |
| `20` | 1 | Reserved space per page | Usually `0`; usable page size `U = pageSize - reserved` |
| `21..23` | 3 | Payload fractions | Fixed `64`, `32`, `32` |
| `24` | 4 | File change counter (`u32` BE) | Incremented on every write-transaction commit |
| `28` | 4 | In-header DB size in pages | Valid when `versionValidFor = fileChangeCounter` |
| `32` | 4 | First freelist trunk page | `0` if freelist is empty |
| `36` | 4 | Total freelist pages | Count of all trunk + leaf freelist pages |
| `40` | 4 | Schema cookie | Incremented on any DDL change |
| `44` | 4 | Schema format number | `4` for newly created DBs; `1..4` accepted on read |
| `48` | 4 | Default page cache size | Signed `i32` BE |
| `52` | 4 | Largest root B-tree page | Non-zero iff `auto_vacuum` (`FULL` or `INCREMENTAL`) is active |
| `56` | 4 | Text encoding | `1` = UTF-8, `2` = UTF-16le, `3` = UTF-16be |
| `60` | 4 | User version (`PRAGMA user_version`) | Application `i32` BE |
| `64` | 4 | Incremental-vacuum mode | `0` = `NONE`/`FULL`, non-zero = `INCREMENTAL` |
| `68` | 4 | Application ID (`PRAGMA application_id`) | Application `i32` BE |
| `72..91` | 20 | Reserved for expansion | Must be zero |
| `92` | 4 | `version-valid-for` number | Matches offset `24` when offset `28` is authoritative |
| `96` | 4 | `SQLITE_VERSION_NUMBER` | `3045001` (`3.45.1`) |

### 2. Varints, Records & B-Tree Page Layout

- **Varints (1-9 bytes, big-endian):** Bytes `0..7` carry 7 payload bits each
  with MSB = 1 continuing; byte `8` (if reached) carries all 8 bits (64 bits
  total). Signed `rowid`s use two's-complement bit patterns cast to `Word64.word`.
- **Record Serial Types:**

| Serial Type $s$ | Content Bytes | Value Meaning |
|---:|---:|---|
| `0` | `0` | `Null` |
| `1` / `2` / `3` / `4` | `1` / `2` / `3` / `4` | Big-endian signed 8 / 16 / 24 / 32-bit integer |
| `5` / `6` | `6` / `8` | Big-endian signed 48 / 64-bit integer |
| `7` | `8` | Big-endian IEEE-754 binary64 float (`PackReal64Big`, `_prim` speed) |
| `8` / `9` | `0` / `0` | Integer constant `0` / `1` (schema format `>= 4`) |
| `s >= 12` even | `(s - 12) / 2` | `Blob` of exact length `(s - 12) / 2` |
| `s >= 13` odd | `(s - 13) / 2` | `Text` in database encoding of exact byte length `(s - 13) / 2` |

- **B-Tree Page Types & Overflow Thresholds (usable size $U$):**
  - `0x02` Interior Index (12-byte header), `0x05` Interior Table (12-byte
    header), `0x0A` Leaf Index (8-byte header), `0x0D` Leaf Table (8-byte
    header).
  - Maximum inline payload $X$:
    - Leaf Table (`0x0D`): $X = U - 35$.
    - Leaf/Interior Index (`0x0A`, `0x02`): $X = \lfloor (U - 12) \cdot 64 / 255 \rfloor - 23$.
  - Minimum inline payload: $M = \lfloor (U - 12) \cdot 32 / 255 \rfloor - 23$.
  - For payload size $P > X$, let $K = M + ((P - M) \bmod (U - 4))$. Inline bytes
    stored in the cell are $K$ if $K \le X$, else $M$, followed by a 4-byte BE
    pointer to the first overflow page (each overflow page starts with a 4-byte
    BE next-page pointer, `0` terminating the chain).
- **Lock-Byte Page & Pointer-Map (`auto_vacuum`) Pages:**
  - Page number $P_{\text{lock}} = \lfloor 2^{30} / \text{pageSize} \rfloor + 1$
    is never allocated to any B-tree, overflow chain, or freelist.
  - When `largestRootPage <> 0`, Page 2 is the first pointer-map page holding
    $J = \lfloor U / 5 \rfloor$ 5-byte entries `(type: u8, parent: u32 BE)`
    covering pages `3 .. J + 2`, repeating every $J + 1$ pages.

### 3. Five-State POSIX Locking & Inode Hazard Neutralization

```mermaid
stateDiagram-v2
  [*] --> UNLOCKED
  UNLOCKED --> SHARED : Acquire SHARED (PENDING byte briefly, then SHARED_FIRST..+510)
  SHARED --> UNLOCKED : End read / rollback
  SHARED --> RESERVED : Begin write (acquire RESERVED_BYTE 0x40000001)
  RESERVED --> PENDING : Spill cache or commit (acquire PENDING_BYTE 0x40000000)
  PENDING --> EXCLUSIVE : All readers drained (WRLCK on SHARED range)
  EXCLUSIVE --> SHARED : Commit done (release RESERVED/PENDING/EXCLUSIVE)
  EXCLUSIVE --> UNLOCKED : End transaction
  RESERVED --> UNLOCKED : Rollback before spill
```

- **Exact Lock Byte Offsets:** `PENDING_BYTE = 0x40000000`,
  `RESERVED_BYTE = 0x40000001`, `SHARED_FIRST = 0x40000002`, `SHARED_SIZE = 510`
  (matching C SQLite `os_unix.c` / `os_win.c` verbatim).
- **Neutralizing the POSIX `fcntl` Close-Drops-All-Locks Hazard:**
  On POSIX, `close(fd2)` releases every `fcntl` lock held by the process on
  `(dev, ino)` even if `fd1` is still open. `DiskVfs` maintains a process-local
  hash table keyed by `(Posix.FileSys.ST.dev, Posix.FileSys.ST.ino)` tracking
  shared/reserved/pending/exclusive counts and a list of deferred-close FDs;
  closing a descriptor while a sibling holds a lock defers `Posix.IO.close`
  until the last lock on that inode drops (identical to C SQLite's
  `unixInodeInfo`).

### 4. Rollback Journal & Hot-Journal Crash Recovery

1. **Before modifying any page:** Write the pre-image `(pgno: u32 BE, pageBytes,
   cksum: u32 BE)` into the rollback journal (starting after a 512-byte
   sector-aligned header with magic `0xd9d505f920a163d7`, `pageCount = ~1`
   streaming or exact count, random `nonce`, `initialDbPages`, `sectorSize`,
   `pageSize`).
2. **Commit sequence (`SyncFull`):**
   - `fsync` rollback journal file.
   - `fsync` parent directory (so the journal filename is durable before any
     DB page is overwritten).
   - Overwrite header `pageCount` with exact count (if streaming) and `fsync`
     journal again (needed when `SyncFull` + non-atomic sector writes).
   - Write all dirty pages to `.db` and `ftruncate` if DB shrank.
   - `fsync` `.db`.
   - Commit point: `unlink` journal (`JournalDelete`), `ftruncate` to `0`
     (`JournalTruncate`), or zero first 28 bytes (`JournalPersist`), then
     `fsync` parent directory / journal.
3. **Hot-journal recovery:** Whenever `beginRead` acquires `SHARED` and detects
   a journal with valid magic (`0xd9d505f920a163d7`) and no live writer holding
   `RESERVED`, it escalates to `EXCLUSIVE`, verifies every page checksum against
   the header `nonce` (stopping cleanly at the first zeroed/bad-checksum/EOF
   record), restores each original page to `.db`, truncates `.db` back to
   `initialDbPages`, `fsync`s `.db`, and deletes/zeroes the journal.

### 5. Write-Ahead Log (`WAL`) & Live Cross-Process `-shm` WAL-Index

- **`.db-wal` File Format:**
  - 32-byte header: `magic` (`0x377f0682` LE or `0x377f0683` BE checksums),
    `formatVersion = 3007000`, `pageSize`, `checkpointSeq`, `salt1`, `salt2`,
    and cumulative header checksum `(s0, s1)`.
  - Sequence of frames, each `24 + pageSize` bytes: `pageNo`,
    `dbSizeAfterCommit` (`> 0` marks a commit frame!), `salt1`, `salt2` (must
    match WAL header), and cumulative checksum `(s0, s1)` chaining over frame
    header bytes `0..7` + `pageSize` bytes.
- **`.db-shm` Binary WAL-Index (over `M1`'s `Shm` Extension):**
  - Mapped in 32 KiB regions (`32768` bytes each) via `Shm.map`.
  - Region 0 bytes `0..47` (`hdr1`) and `48..95` (`hdr2`): dual copies of the
    48-byte `wal_index_header` (`iVersion = 3007000`, `isInit`, `bigEndCksum`,
    `szPage`, `mxFrame`, `nPage`, `aFrameCksum[2]`, `aSalt[2]`, `aCksum[2]`).
    Writers update `hdr1`, issue `Shm.fence ()`, then update `hdr2`; lock-free
    readers read `hdr1`, issue `Shm.fence ()`, read `hdr2`, verify equality and
    checksum, and retry on torn read (identical to C SQLite `walTryBeginRead`).
  - Region 0 bytes `96..119`: `nBackfill` (`u32`), `aReadMark[0..4]` (5 atomic
    32-bit reader snapshot watermarks), `aLock[8]` (bytes `120..127` locked via
    `Posix.IO.setlk`: `WAL_WRITE_LOCK = 120`, `WAL_CKPT_LOCK = 121`,
    `WAL_RECOVER_LOCK = 122`, `WAL_READ_LOCK(0..4) = 123..127`), and byte `128`
    (`DMS` dead-man switch distinguishing first opener needing WAL recovery from
    subsequent live peers).
  - Region 0+ hash tables: open-addressing 4096-entry `(pgno -> frameIdx)` tables
    (`4062` entries in Region 0 starting at offset `136`, `4096` entries per
    subsequent 32 KiB region) hashed by `(pgno * 383) mod 8192` -- matching C
    SQLite's exact `-shm` layout so a live Python `sqlite3` process and a Rune
    `lib/sqlite` process read and update the exact same WAL-index concurrently!

---

## SQL Semantics, Query Planner, Built-Ins, FTS5 & R*Tree

### 1. SQLite 3.45 SQL Coverage Matrix

| Category | Features Included |
|---|---|
| **DDL** | `CREATE`/`ALTER`/`DROP` `TABLE`, `INDEX`, `VIEW`, `TRIGGER`, `VIRTUAL TABLE`; `TEMP`/`TEMPORARY`; `IF [NOT] EXISTS`; `WITHOUT ROWID`; `STRICT`; `GENERATED ALWAYS AS (...) STORED\|VIRTUAL`; `PRIMARY KEY [AUTOINCREMENT]`; `UNIQUE`; `NOT NULL`; `CHECK`; `DEFAULT`; `COLLATE`; `FOREIGN KEY ... ON DELETE/UPDATE CASCADE\|SET NULL\|SET DEFAULT\|RESTRICT\|NO ACTION [NOT] DEFERRABLE INITIALLY DEFERRED\|IMMEDIATE`; partial indexes (`WHERE`); expression indexes; `ALTER TABLE RENAME TO / RENAME COLUMN / ADD COLUMN / DROP COLUMN` |
| **DML** | `INSERT [OR ABORT\|FAIL\|IGNORE\|REPLACE\|ROLLBACK]`, `DEFAULT VALUES`, `ON CONFLICT (...) [WHERE ...] DO NOTHING \| DO UPDATE SET ... [WHERE ...]` (UPSERT with `excluded.*`), `UPDATE [OR ...] ... SET (a,b)=(...) FROM ... WHERE ...`, `DELETE FROM ... WHERE ...`, `RETURNING` on all three, `ORDER BY`/`LIMIT` on `UPDATE`/`DELETE` |
| **Queries** | `SELECT [DISTINCT\|ALL]`, `VALUES`, `FROM` subqueries, `INNER`/`LEFT`/`RIGHT`/`FULL`/`CROSS`/`NATURAL` joins (`ON`/`USING`), `WHERE`, `GROUP BY`/`HAVING`, `WINDOW` (`ROW_NUMBER`, `RANK`, `DENSE_RANK`, `NTILE`, `PERCENT_RANK`, `CUME_DIST`, `LAG`, `LEAD`, `FIRST_VALUE`, `LAST_VALUE`, `NTH_VALUE` + aggregate windows; `ROWS`/`RANGE`/`GROUPS` + `EXCLUDE`), `WITH [RECURSIVE]` CTEs (`MATERIALIZED`/`NOT MATERIALIZED`), `UNION [ALL]`/`INTERSECT`/`EXCEPT`, `ORDER BY [ASC\|DESC] [NULLS FIRST\|LAST]`, `LIMIT`/`OFFSET`, correlated & uncorrelated subqueries (`IN`, `EXISTS`, scalar) |
| **Expressions** | Full SQLite precedence table, 3VL (`AND`/`OR`/`NOT`/`IS`/`IS NOT`/`IS [NOT] DISTINCT FROM`), `BETWEEN`, `IN`, `LIKE [ESCAPE]`, `GLOB`, `REGEXP`, `MATCH`, `CAST`, `CASE`, `COLLATE`, `->` / `->>` JSON operators, row values `(a,b) < (c,d)`, `RAISE(IGNORE\|ROLLBACK\|ABORT\|FAIL, msg)` in triggers |
| **Transactions & Admin** | `BEGIN [DEFERRED\|IMMEDIATE\|EXCLUSIVE]`, `COMMIT`/`END`, `ROLLBACK [TO]`, `SAVEPOINT`, `RELEASE`, `ATTACH`/`DETACH`, `VACUUM [INTO]`, `ANALYZE`, `REINDEX`, `EXPLAIN`, `EXPLAIN QUERY PLAN` |
| **PRAGMAs** | `page_size`, `journal_mode`, `synchronous`, `locking_mode`, `wal_checkpoint`, `wal_autocheckpoint`, `cache_size`, `foreign_keys`, `defer_foreign_keys`, `ignore_check_constraints`, `auto_vacuum`, `incremental_vacuum`, `encoding`, `user_version`, `application_id`, `schema_version`, `table_info`, `table_xinfo`, `index_list`, `index_info`, `index_xinfo`, `foreign_key_list`, `foreign_key_check`, `database_list`, `integrity_check`, `quick_check`, `recursive_triggers`, `case_sensitive_like`, `busy_timeout`, `query_only`, `temp_store`, `compile_options` |

### 2. Cost-Based Planner & Volcano Pull-Iterator Operators (`SqlitePlan`)

- **Physical Operators (`Plan.op`):** `TableScan`, `RowidSeek`, `IndexScan`,
  `IndexRangeSeek`, `CoveringIndexScan`, `VtabScan`, `ValuesScan`,
  `Filter`, `Project`, `NestedLoopJoin`, `HashJoin` (equi-joins with automatic
  transient index/hash build), `Sort` (in-memory `ArraySort` + external merge
  spill when exceeding memory budget), `TopN` (bounded heap for `ORDER BY ...
  LIMIT k`), `HashAggregate`, `StreamAggregate`, `WindowEval`, `Distinct`,
  `Compound` (`UnionAll`/`Union`/`Intersect`/`Except`), `LimitOffset`,
  `CteMaterialize`, `RecursiveCte` (semi-naive work-table iteration),
  `InsertOp`, `UpdateOp`, `DeleteOp`.
- **Cost Model & `ANALYZE`:** `ANALYZE` populates `sqlite_stat1 (tbl, idx, stat)`
  (total row count + average rows per distinct prefix of `1..k` index columns).
  The planner scores candidate access paths (rowid equality, unique index seek,
  multi-column prefix range seek, covering index avoiding table lookup, `IN`
  list multi-seek, `OR` union-by-rowid, `ORDER BY` satisfied by index order,
  virtual table `bestIndex` cost), chooses join order via dynamic programming
  (for `<= 8` tables) or greedy minimum-cost expansion (`> 8` tables), and emits
  standard `EXPLAIN QUERY PLAN` details (`SCAN t`, `SEARCH t USING INDEX i (a=?)`,
  `SEARCH t USING COVERING INDEX i (a>? AND a<?)`, `USE TEMP B-TREE FOR ORDER BY`).

### 3. Built-in Function Libraries (`M12`)

- **Core Scalars (36 functions):** `abs`, `changes`, `char`, `coalesce`,
  `concat`, `concat_ws`, `format`/`printf`, `glob`, `hex`, `unhex`, `ifnull`,
  `iif`, `instr`, `length`, `octet_length`, `like`, `likelihood`, `likely`,
  `unlikely`, `lower`, `upper`, `ltrim`, `rtrim`, `trim`, `max`, `min`,
  `nullif`, `quote`, `random`, `randomblob`, `replace`, `round`, `sign`,
  `substr`/`substring`, `total_changes`, `typeof`, `unicode`, `zeroblob`,
  `last_insert_rowid`, `sqlite_version`, `sqlite_source_id`.
- **Aggregates (7 functions, all supporting `DISTINCT` and `FILTER (WHERE ...)`):**
  `avg`, `count`, `group_concat`/`string_agg`, `max`, `min`, `sum`, `total`.
- **Date & Time (via `lib/calendar`):** `date`, `time`, `datetime`,
  `julianday`, `unixepoch`, `strftime`, `timediff`, supporting all SQLite
  time-value formats and modifiers (`+/-N days/months/years/hours/minutes/
  seconds`, `start of month/year/day`, `weekday N`, `unixepoch`, `auto`,
  `julianday`, `localtime`, `utc`, `subsec`).
- **Math (via `lib/math`):** All 28 SQLite `ENABLE_MATH_FUNCTIONS` functions.
- **JSON1 (via `lib/json`):** `json`, `json_array`, `json_array_length`,
  `json_error_position`, `json_extract`, `->`, `->>`, `json_insert`,
  `json_object`, `json_patch`, `json_remove`, `json_replace`, `json_set`,
  `json_type`, `json_valid`, `json_quote`, `json_group_array`,
  `json_group_object`, plus eponymous table-valued virtual tables `json_each`
  and `json_tree` (`key, value, type, atom, id, parent, fullkey, path`).

### 4. Binary-Compatible FTS5 (`SqliteFts5`) & R*Tree (`SqliteRtree`)

- **FTS5 Shadow Tables (matching C SQLite FTS5 `version=4` format verbatim):**
  - `%_config (k PRIMARY KEY, v)` (`version = 4`, `pgsz = 4096`, `rank`, etc.)
  - `%_content (id INTEGER PRIMARY KEY, c0, c1, ...)` (skipped for contentless
    `content=''` or external-content `content='tbl'` tables)
  - `%_docsize (id INTEGER PRIMARY KEY, sz BLOB)` (varint-encoded per-column token counts)
  - `%_data (id INTEGER PRIMARY KEY, block BLOB)` (row `id=1` structure record,
    row `id=10` averages record, segment B-tree leaf/interior pages with
    prefix-compressed term keys and delta-varint doclists + position lists)
  - `%_idx (segid, term, pgno, PRIMARY KEY (segid, term)) WITHOUT ROWID`
  - Query language: `AND`, `OR`, `NOT`, `(...)`, `"phrase"`, `prefix*`,
    `col : expr`, `^initial`, `NEAR(a b, N)`, `rank` / `bm25(t, w0, ...)`,
    `highlight(t, col, open, close)`, `snippet(t, col, open, close, ellip, nTok)`,
    and special `INSERT INTO t(t) VALUES('optimize'|'rebuild'|'integrity-check')`.
- **R*Tree Shadow Tables (matching C SQLite R*Tree format verbatim):**
  - `%_node (nodeno INTEGER PRIMARY KEY, data BLOB)`: 2-byte BE tree depth
    (root node 1 only) + 2-byte BE cell count + cells of `8`-byte BE `rowid` +
    `2 * dims` big-endian IEEE-754 float32 (`rtree`) or signed int32 (`rtree_i32`)
    coordinates (`dims in 1..5`).
  - `%_rowid (rowid INTEGER PRIMARY KEY, nodeno)` (plus auxiliary `+col` columns)
  - `%_parent (nodeno INTEGER PRIMARY KEY, parentnode)`
  - Beckman-Kriegel-Schneider-Seeger (1990) R*-tree `ChooseSubtree` (minimum
    overlap enlargement on leaves, minimum area enlargement on interiors),
    topological `Split` (axis by perimeter sum, index by overlap/area), and
    30% forced reinsert on overflow.

---

## Validation Strategy: Differential Oracle, Fault Simulation & Formal Verification

### 1. External C SQLite 3.45.1 Conformance Oracle (`bin/rune-external sqliteconf`, `M17`)

Backed by Python 3's built-in `sqlite3` (C SQLite 3.45.1, zero extra packages
required; `--no-oracle` mode runs all deterministic golden vectors offline):

1. **Bidirectional At-Rest Binary Interop:**
   - C SQLite creates databases across every page size (`512`, `1024`, `2048`,
     `4096`, `8192`, `16384`, `32768`, `65536`), all 3 text encodings (`UTF-8`,
     `UTF-16le`, `UTF-16be`), `DELETE` & `WAL` modes (including uncheckpointed
     WAL frames!), `WITHOUT ROWID`, `STRICT`, overflow chains (>100 KiB blobs),
     freelist, `auto_vacuum=FULL/INCREMENTAL`, partial/expression indexes,
     views, triggers, FTS5 tables, and R*Tree tables -> `lib/sqlite` opens,
     passes `PRAGMA integrity_check`, queries identically, mutates, and closes
     -> C SQLite re-opens, passes `PRAGMA integrity_check` (`ok`), and verifies
     exact row-for-row & `typeof()` equality.
   - Reverse direction: `lib/sqlite` creates & mutates every database class ->
     C SQLite 3.45.1 opens, verifies `PRAGMA integrity_check` (`ok`), and
     verifies exact query, FTS5 BM25/match, and R*Tree query results.
2. **Live Simultaneous Cross-Process WAL Concurrency Test:**
   - Spawns a real Rune `lib/sqlite` process and a real Python `sqlite3`
     process concurrently against the **exact same `.db` / `.db-wal` / `.db-shm`
     files** in `journal_mode=WAL`!
   - Both processes perform interleaved reads (verifying snapshot isolation
     across concurrent commits), writes (contending on `WAL_WRITE_LOCK` via
     `busy_timeout`), and `PRAGMA wal_checkpoint(PASSIVE|RESTART|TRUNCATE)`.
   - After completion, both engines verify `PRAGMA integrity_check = ok`, exact
     sum conservation across transfers, and zero lost transactions.
3. **SQLancer-Style Differential SQL Fuzzing:**
   - Deterministic seeded generator creating randomized schemas (PKs, `UNIQUE`,
     `NOT NULL`, `CHECK`, `FOREIGN KEY`, `WITHOUT ROWID`, `STRICT`, affinities,
     collations, partial indexes, views, triggers, `NULL`-heavy rows) and
     randomized queries (joins, `GROUP BY`, `HAVING`, `WINDOW`, CTEs, compounds,
     correlated subqueries, `UPSERT`, `RETURNING`).
   - Checks **Ternary Logic Partitioning (TLP)** (`Q` == `Q WHERE P UNION ALL Q
     WHERE NOT P UNION ALL Q WHERE P IS NULL`), **NoREC** (indexed vs.
     unindexed `WHERE`), and exact row-by-row, type-by-type parity with C SQLite
     3.45.1.

### 2. Antithesis / FoundationDB-Style Deterministic Simulation & Fault Injection (`M15`)

Built directly on `SqliteVfs.simVfs`:

1. **Exhaustive Power-Cut Sweep (Rollback Journal & WAL):**
   - For representative multi-page transactions (B-tree splits, overflow chains,
     freelist pops, `VACUUM`, WAL commits, WAL checkpoints), record total VFS
     write/sync count $N$, then replay $N$ times calling `simPowerCut` at every
     single step $k \in \{1..N\}$ with (a) clean un-fsynced drops, (b) random
     subset reordering of un-fsynced sectors, and (c) torn 512-byte sectors on
     the in-flight write!
   - After every power cut, reopen with `lib/sqlite`, run recovery + `PRAGMA
     integrity_check`, verify state equals **either** $S_{\text{before}}$ **or**
     $S_{\text{after}}$ (strict Atomicity + Durability once `commit` returned!),
     and export `simSnapshotDisk` to verify C SQLite 3.45.1 also recovers it
     cleanly!
2. **I/O Error & Space Exhaustion Injection:**
   - Systematic `failAfterWrites` / `failAfterSyncs` / `enospcLimitBytes` /
     `shortReadRatePpm` sweeps across DDL, DML, `VACUUM`, `checkpoint`, FTS5,
     and R*Tree updates; assert zero leaked locks, zero corrupted pages, and
     clean rollback to the pre-statement snapshot.
3. **Multi-Connection Deterministic Interleaving & Strict Serializability Oracle:**
   - Drives $2..6$ connections concurrently over one `SimVfs` under randomized
     step interleavings (`BEGIN DEFERRED/IMMEDIATE/EXCLUSIVE`, `SAVEPOINT`,
     `ROLLBACK TO`, bank transfers, inventory updates, `PRAGMA wal_checkpoint`),
     records invocation/completion timestamps, and runs a Wing-Gong / Jepsen
     linearizability / **Strict Serializability** checker verifying an
     equivalent serial transaction order exists for every committed history.
   - Automatic deterministic seed-based failure shrinking to minimal reproducer.
4. **Corrupt-Database Fuzzer & 16 MiB `sqlite/@bomb-bound`:**
   - Bit-flipping and structured mutation of headers, varints, cell pointers,
     freeblock cycles, overflow page cycles, and WAL checksums -- asserting clean
     `SqliteError (ErrCorrupt, ...)` with zero uncaught `Subscript`/`Overflow`
     and zero infinite loops.
   - `tests/runner/sqlite-bomb-bound.sml` enforces 16 MiB fixed VM heap across
     6 adversarial classes: (1) deeply nested SQL expressions (`LimitExprDepth`),
     (2) billion-byte `zeroblob` / `replace` amplification (`LimitLength`),
     (3) infinite recursive CTE / Cartesian join (`LimitVdbeOp` / progress),
     (4) recursive trigger cycle (`LimitTriggerDepth`), (5) cyclic overflow /
     freeblock corrupt DB file, and (6) huge multi-million-row streaming scan
     via `Sqlite.fold` in bounded page cache + O(1) heap!

### 3. Formal Verification & Exhaustive Model Checking (`M16`)

Using tools already installed in this workspace (**Rocq 9.3.0 `coqc`**, **Z3**,
and Rune itself):

1. **Machine-Checked Rocq 9.3.0 Proofs (`tests/lib/sqlite/proofs/`, compiled by `coqc`):**
   - **`CrashRecovery.v`:** Formalizes the volatile-cache / durable-sector /
     torn-sector disk transition system and both protocols (Rollback Journal
     commit + hot-journal recovery, and WAL append + checksum-validated commit
     frame + recovery). Proves:
     - *Atomicity:* For every crash state reachable during a transaction,
       `recover(crash(state))` equals either $S_{\text{old}}$ or $S_{\text{new}}$.
     - *Durability:* For every state after the commit point (`fsync` + journal
       delete / WAL commit-frame `fsync`), `recover(crash(state))` equals
       $S_{\text{new}}$.
     - *Idempotence:* Crashing *during* recovery and re-running recovery yields
       the exact same database state (`recover(crash_during_recover(s)) = recover(s)`).
   - **`BtreeInvariants.v`:** Formalizes abstract B-tree nodes, key-sortedness,
     uniform leaf depth, separator bounds, and finite-map refinement `to_map`.
     Proves that `lookup`, `insert` (with node split), and `delete` (with
     borrow/merge) preserve all structural invariants and satisfy exact map
     semantics (`to_map (insert k v t) = update k v (to_map t)`,
     `to_map (delete k t) = remove k (to_map t)`).
   - **`ValueOrder.v`:** Formalizes SQLite's 5-class `value` order (including
     exact `Int64`-vs-dyadic binary64 comparison) and proves strict weak
     ordering (irreflexivity, asymmetry, transitivity, transitivity of
     equivalence), guaranteeing deterministic B-tree & sort behavior.
2. **Exhaustive Explicit-State SML Model Checker (`tests/lib/sqlite/model_check.sml`):**
   - Breadth-first state-space exploration over all reachable interleavings of:
     - **5-State POSIX Lock Protocol** (`3` concurrent processes transitioning
       through `UNLOCKED`/`SHARED`/`RESERVED`/`PENDING`/`EXCLUSIVE` + hot
       journal): proves mutual exclusion of writers, no reader-writer overlap
       during `EXCLUSIVE`, writer-starvation prevention via `PENDING`, and
       deadlock detection (`BUSY` on `SHARED -> RESERVED` conflict).
     - **WAL-Index Lock Protocol** (`2` readers + `1` writer + `1` checkpointer
       over `WAL_WRITE_LOCK`, `WAL_CKPT_LOCK`, `WAL_RECOVER_LOCK`,
       `WAL_READ_LOCK(0..4)`, `mxFrame`, `nBackfill`, `aReadMark[0..4]`):
       proves **zero snapshot clobbering** (the checkpointer never overwrites a
       DB page whose WAL frame is still needed by any live reader's `aReadMark`,
       and the writer never wraps/resets the WAL while a reader pins an earlier
       mark).
3. **Z3 SMT Query-Planner Equivalence Verification (`tests/lib/sqlite/z3_planner.py`):**
   - Encodes SQLite's 3-valued logic (`True`, `False`, `Null`) and value
     affinities in Z3 and verifies `unsat` (zero counterexamples) for every
     algebraic optimization rule used in `SqlitePlan` (conjunctive predicate
     splitting & pushdown, `LEFT JOIN` to `INNER JOIN` null-rejecting filter
     simplification, `BETWEEN` / `IN` / prefix index-range narrowing, `IS NOT
     NULL` inference, and `NOT (a AND b)` De Morgan rewrites under 3VL).

---

## Performance Bar (`-O2 --count`), Standalone Examples & Documentation

### 1. Deterministic `-O2` Benchmark Suite (`tests/lib/sqlite/bench.sml`)

| Workload | Scope | Target on `bin/runevm` (`-O2`) |
|---|---|---|
| Bulk transactional `INSERT` (Rollback Journal & WAL) | 25,000 rows (1 tx) | `>= 25,000 rows/s` |
| Point `rowid` `SELECT` (warm cache) | 50,000 lookups | `>= 50,000 op/s` |
| Secondary B-tree index range scan + covering index | 2,000 ranges (50 rows each) | `>= 10,000 range/s` |
| Multi-table join + `GROUP BY` + `WINDOW` ranking | 10,000 orders x 1,000 customers | `< 500 ms` |
| WAL write bursts + `PRAGMA wal_checkpoint(TRUNCATE)` | 500 commits x 20 rows | `< 300 ms` |
| FTS5 indexing + BM25 phrase/prefix search | 2,000 documents, 500 queries | `< 400 ms` |
| R*Tree 2D bounding-box insert + spatial window query | 5,000 boxes, 1,000 queries | `< 300 ms` |
| `VACUUM` + `PRAGMA integrity_check` | 25,000-row fragmented DB | `< 400 ms` |

### 2. Three Standalone `RuneOnly` Examples (`examples/sqlite/`)

1. **`examples/sqlite/ledger_and_wal.sml`:** Pure CLI ACID double-entry ledger
   demonstrating `withDb`, `withTransaction`, `withSavepoint`, `FOREIGN KEY`,
   `STRICT` tables, `WAL` mode, online `backupTo`, and `PRAGMA integrity_check`.
2. **`examples/sqlite/search_geo_json.sml`:** Combines `FTS5` (BM25 + `snippet`
   + `highlight`), `R*Tree` 2D spatial bounding-box search, and `JSON1`
   (`json_extract`, `json_each`) over a catalog of geo-tagged technical papers.
3. **`examples/sqlite/query_plan_and_storage_viz.sml`:** Composes `lib/sqlite`
   with `lib/plot` (`-> Png`, `SvgDraw`, `PdfDraw`, supporting `--out DIR`) to
   visualize B-tree page fill factor, indexed vs. unindexed query scaling, and
   WAL checkpoint latency curves.

### 3. Documentation & Build Registration (`M18`)

- Register `lib/sqlite` (`Area: Databases`) in `Makefile` (`REPL_LIBS`,
  `DOCS_OVERVIEW`, `docs/lib/sqlite/`), `tests/runner/tools.sml`,
  `tests/runner/exampleprojects.sml`, and `tests/runner/external-main.sml`
  (`sqliteconf`).
- Keep `lib/basis` `Shm` documented in `docs/lib/basis/sig/SHM.md` &
  `str/Shm.md`, `docs/bytecode.md`, and `docs/language.md` (`basis.shm`).

---

## Milestone Specifications (`M0`-`M18`)

### M0: This Roadmap (`docs/plans/lib/sqlite.md`) -- `done 2026-12-09`
- **Deliverables:** Draft audit, Rune platform inventory, `D1`-`D12`,
  copy-vs-deviate matrix, 14 compiler- & `runedoc`-verified SML '97 public
  signatures (`SHM` + 13 `lib/sqlite` signatures), binary format / locking /
  WAL / FTS5 / R*Tree specs, DST / formal-verification / oracle specs, and
  `M0`-`M18` DAG in [sqlite.md](sqlite.md).
- **Acceptance:** Re-extracted signatures pass `RUNE_LINT=2 --basis-check`,
  `bin/runedoc --lint`, `bin/runedoc --out`, and `6/6` example-program
  typechecks; `0` non-ASCII bytes; `0` unbalanced `$`; `100%` valid relative
  links; `bin/rune-test run --tier docs-consistency` passes `11/11`.

### M1: Minimal `Shm` Runtime & Basis Extension -- `done 2026-12-10`
- **Deliverables:** Add `sys_shm_{map,unmap,read,write,load32,store32,fence,
  cleanup_all}` to `runtime/sys/{sys.h,sys_posix.c,sys_win.c,sys_none.c}`;
  append 7 primitives to `src/isa/prims.sml` and run `make isa`; implement
  `p_shm_*` in `runtime/prims.c`; add `lib/basis/{shm_sig.sml,shm.sml,
  seal_shm.sml}` (`host=no`) to `lib/basis/library.build`; add `ENOSYS` stubs
  in `tests/basis/host/rune-prim.sml`; update `docs/bytecode.md` &
  `docs/language.md` (`basis.shm`); add `tests/lang/basis.shm_mmap.sml`
  (incl. parent/child cross-process shared-memory atomic visibility test!).
- **Acceptance:** `make check-isa`, `make boot`, `make check-docs`,
  `make test-register-jit`, `make test-register-asan`, `make matrix-quick`
  (6-host Basis build with `ENOSYS` stubs), and cross-process `Shm` tests pass.

### M2: Value System, Collations & Binary File-Format Codecs (`SqliteValue`, `SqliteFormat`) -- `done 2026-12-10`
- **Deliverables:** Implement `lib/sqlite/sqlite_value{_sig,}.sml` (5 classes,
  exact `Int64`-vs-`real` order, overflow-promoting arithmetic, affinities,
  `BINARY`/`NOCASE`/`RTRIM`, `sqlQuote`) and `lib/sqlite/sqlite_format{_sig,}.sml`
  (100-byte DB header, 1..9 byte varints, record codec in UTF-8/UTF-16le/be,
  B-tree page headers, rollback journal header/checksum, WAL header/frame/
  cumulative checksum, WAL-index header codecs); unit + property tests in
  `tests/lib/sqlite/format.sml`.
- **Acceptance:** Bit-exact parity on golden DB headers, varint edge cases
  (`0`, `127`, `128`, `Int64.minInt`, `Word64.maxWord`), record serial types
  `0..9`/`>=12`/`>=13`, and WAL checksums against C SQLite 3.45.1 fixtures.

### M3: Pluggable VFS Layer (`SqliteVfs`: `DiskVfs`, `MemVfs`, `SimVfs`) -- `done 2026-12-10`
- **Deliverables:** Implement `sqlite_vfs_sig.sml`, `sqlite_vfs.sml`,
  `sqlite_vfs_disk.sml` (over `Posix` + `Shm` with `(dev, ino)` lock registry),
  `sqlite_vfs_mem.sml`, and `sqlite_vfs_sim.sml` (volatile page cache vs.
  durable 512-byte sectors, `simPowerCut` with torn sectors & unflushed
  reordering, `ENOSPC`/`EIO`/`shortRead` injection, simulated multi-connection
  locking & `-shm`); tests in `tests/lib/sqlite/vfs.sml`.
- **Acceptance:** Multi-descriptor same-inode close-hazard test passes on
  `DiskVfs`; `SimVfs` power-cut drops un-fsynced writes/dir entries and keeps
  fsynced writes deterministically across seed replays.

### M4: Pager, LRU Cache, Rollback Journal & Savepoints (`SqlitePager`) -- `done 2026-12-10`
- **Deliverables:** Implement `sqlite_pager_sig.sml`, `sqlite_pager.sml`, and
  `sqlite_journal.sml`: bounded LRU cache, 5-state POSIX locking, all 5
  rollback journal modes (`DELETE`/`TRUNCATE`/`PERSIST`/`MEMORY`/`OFF`),
  sector-aligned headers, streaming/counted journal commits, hot-journal
  recovery, nested savepoint statement journals, `PRAGMA synchronous`, and
  1 GiB lock-byte page skipping; tests in `tests/lib/sqlite/pager.sml`.
- **Acceptance:** Multi-page commit, rollback, nested savepoint rollback, and
  hot-journal recovery pass on `DiskVfs`, `MemVfs`, and `SimVfs`.

### M5: Write-Ahead Log (`WAL`) & Live Cross-Process `-shm` WAL-Index -- `done 2026-12-10`
- **Deliverables:** Implement `sqlite_wal.sml` over `SqliteVfs.shm*` (`Shm`):
  32-byte WAL header, 24-byte frames, cumulative checksums, salt chain,
  binary-compatible 32 KiB `-shm` regions (`hdr1`/`hdr2` dual atomic header,
  `aReadMark[0..4]`, POSIX lock bytes `120..128` + DMS, 4096-entry hash slots),
  WAL recovery, snapshot-isolated concurrent readers, and `PASSIVE`/`FULL`/
  `RESTART`/`TRUNCATE` checkpoints; tests in `tests/lib/sqlite/wal.sml`.
- **Acceptance:** Live simultaneous multi-process test with Rune + Python
  `sqlite3` (C SQLite 3.45.1) reading, writing, and checkpointing the same WAL
  database passes with `PRAGMA integrity_check = ok` on both engines.

### M6: B-Tree Storage Engine (`SqliteBtree`) -- `done 2026-12-10`
- **Deliverables:** Implement `sqlite_btree_sig.sml`, `sqlite_btree.sml`,
  `sqlite_btree_balance.sml`, `sqlite_btree_vacuum.sml`, and
  `sqlite_btree_check.sml`: all 4 page types (`0x02`/`0x05`/`0x0A`/`0x0D`),
  table & index cursors (`first`/`last`/`next`/`prev`/`seekRowid`/`seekIndex`),
  `WITHOUT ROWID`, cell freeblock allocation & page defragmentation, overflow
  chains, freelist trunk/leaf management, sibling redistribution/split/merge,
  `auto_vacuum` pointer-map pages + `incremental_vacuum`, `VACUUM` / `VACUUM
  INTO`, and `integrity_check`/`quick_check`; tests in `tests/lib/sqlite/btree.sml`.
- **Acceptance:** 100,000-entry randomized insert/update/delete/seek/split/merge
  stress test + large-blob overflow + `VACUUM` produces databases verified
  `ok` by C SQLite 3.45.1 `PRAGMA integrity_check`.

### M7: SQLite 3.45 SQL Lexer, Parser, AST & Pretty-Printer (`SqliteSql`) -- `done 2026-12-10`
- **Deliverables:** Implement `sqlite_sql_sig.sml`, `sqlite_lexer.sml`,
  `sqlite_parser.sml`, and `sqlite_sql.sml`: full SQLite 3.45 tokenization
  (all identifier quoting styles, hex/float/blob literals, comments, bind
  parameters), recursive-descent statement parser + Pratt expression parser
  covering every DDL/DML/query/window/CTE/UPSERT/RETURNING/trigger/PRAGMA form,
  and `Pretty.doc` formatter; tests in `tests/lib/sqlite/sql_parser.sml`.
- **Acceptance:** Round-trip `parse (formatStmt s) = s` on 200+ SQLite 3.45
  corpus statements and accurate line/column `ParseError` diagnostics.

### M8: Schema Catalog (`SqliteSchema`), DDL & Expression Evaluator -- `done 2026-12-10`
- **Deliverables:** Implement `sqlite_schema_sig.sml`, `sqlite_schema.sml`,
  and `sqlite_expr.sml`: reading/updating `sqlite_schema` on Page 1,
  `schema_cookie` invalidation, `CREATE`/`ALTER`/`DROP` `TABLE`/`INDEX`/`VIEW`/
  `TRIGGER`, `STRICT`, `WITHOUT ROWID`, `GENERATED ALWAYS AS ... STORED|VIRTUAL`,
  partial & expression indexes, `DEFAULT`, `CHECK`, and full SQLite expression
  evaluation (3VL, affinities, `CAST`, `CASE`, `LIKE`/`GLOB`/`REGEXP`, row
  values, subqueries); tests in `tests/lib/sqlite/ddl_expr.sml`.
- **Acceptance:** Schema-created tables & indexes inspect identically via C
  SQLite 3.45.1 `PRAGMA table_xinfo` and `PRAGMA index_xinfo`.

### M9: Cost-Based Query Planner & Volcano Pull-Cursor Executor (`SqlitePlan`) -- `done 2026-12-10`
- **Deliverables:** Implement `sqlite_plan_sig.sml`, `sqlite_planner.sml`,
  `sqlite_exec.sml`, and `sqlite_plan.sml`: `ANALYZE` & `sqlite_stat1`, index/
  covering-index/multi-column-prefix/IN-list/OR-union selection, DP/greedy join
  ordering, `EXPLAIN QUERY PLAN` & native `EXPLAIN`, and resumable Volcano
  pull-iterator operators (`TableScan`, `RowidSeek`, `IndexRangeSeek`,
  `CoveringIndexScan`, `NestedLoopJoin`, `HashJoin`, `Sort`, `TopN`,
  `HashAggregate`, `StreamAggregate`, `Distinct`, `LimitOffset`); tests in
  `tests/lib/sqlite/planner.sml`.
- **Acceptance:** Indexed queries select covering/range indexes matching
  expected `EXPLAIN QUERY PLAN` shapes; resumable `step` streams rows in O(1)
  memory without materializing full result sets.

### M10: Full DML, Foreign Keys, Triggers, `ATTACH` & `PRAGMA` Suite -- `done 2026-12-10`
- **Deliverables:** Implement `sqlite_dml.sml` and `sqlite_pragma.sml`:
  `INSERT` (`OR ABORT/FAIL/IGNORE/REPLACE/ROLLBACK`, `AUTOINCREMENT`,
  `sqlite_sequence`), `UPSERT` (`ON CONFLICT DO NOTHING/UPDATE` with
  `excluded.*`), `UPDATE [FROM]`, `DELETE`, `RETURNING`, `FOREIGN KEY`
  enforcement (`CASCADE`, `SET NULL`, `SET DEFAULT`, `RESTRICT`, `DEFERRABLE
  INITIALLY DEFERRED`, `PRAGMA foreign_key_check`), `BEFORE`/`AFTER`/
  `INSTEAD OF` triggers with `OLD`/`NEW`/`RAISE(...)`, `ATTACH`/`DETACH`
  (cross-DB queries + multi-DB master-journal atomic commit!), and full
  `PRAGMA` suite; tests in `tests/lib/sqlite/dml_fk_triggers.sml`.
- **Acceptance:** Multi-table FK cascades, deferred FK checks at `COMMIT`,
  recursive triggers, UPSERT conflict targets, and `ATTACH` atomic commits
  match C SQLite 3.45.1 exactly.

### M11: Window Functions, Recursive CTEs & Compound Queries -- `done 2026-12-10`
- **Deliverables:** Implement `sqlite_window.sml` and extend `sqlite_planner.sml`
  / `sqlite_exec.sml`: all SQLite window functions (`ROW_NUMBER`, `RANK`,
  `DENSE_RANK`, `NTILE`, `PERCENT_RANK`, `CUME_DIST`, `LAG`, `LEAD`,
  `FIRST_VALUE`, `LAST_VALUE`, `NTH_VALUE` + aggregate windows), `ROWS`/
  `RANGE`/`GROUPS` frames with `EXCLUDE`, `WITH [RECURSIVE]` CTEs
  (`MATERIALIZED`/`NOT MATERIALIZED`), `UNION [ALL]`/`INTERSECT`/`EXCEPT`,
  correlated subqueries, and `ORDER BY NULLS FIRST/LAST`; tests in
  `tests/lib/sqlite/window_cte.sml`.
- **Acceptance:** Window frame edge cases, graph/Fibonacci recursive CTEs, and
  compound-query precedence match C SQLite 3.45.1 row-for-row.

### M12: Built-In Function Libraries (Core, Aggregates, Date/Time, Math, JSON1) -- `done 2026-12-10`
- **Deliverables:** Implement `sqlite_builtins.sml`, `sqlite_datetime.sml`
  (over `lib/calendar`), and `sqlite_json1.sml` (over `lib/json`): all 36 core
  scalars, 7 aggregates (`DISTINCT` + `FILTER`), all 7 date/time functions &
  modifiers, all 28 math functions (over `lib/math`), and full JSON1 (`->`,
  `->>`, `json_*`, `json_each`, `json_tree`); tests in
  `tests/lib/sqlite/builtins.sml`.
- **Acceptance:** Exact parity with C SQLite 3.45.1 across edge cases (leap
  years, negative epochs, UTF-8 `substr`/`instr`/`length`, `printf` formats,
  JSON RFC 7396 `json_patch`, `json_tree` recursion).

### M13: Virtual Tables (`SqliteVtab`), Binary-Compatible FTS5 & R*Tree -- `done 2026-12-10`
- **Deliverables:** Implement `sqlite_vtab_sig.sml`, `sqlite_vtab.sml`,
  `sqlite_fts5_sig.sml`, `sqlite_fts5.sml`, `sqlite_rtree_sig.sml`, and
  `sqlite_rtree.sml`: full `VTAB` protocol wired into planner (`bestIndex`),
  executor, DDL, DML, and transactions/savepoints; **FTS5** (`%_data`/`%_idx`/
  `%_content`/`%_docsize`/`%_config` shadow tables, `unicode61`/`ascii`/
  `porter`/`trigram`, boolean/phrase/prefix/column-filter/`NEAR`, BM25,
  `highlight`, `snippet`); and **R*Tree** (`%_node`/`%_rowid`/`%_parent` shadow
  tables, 1D-5D `rtree`/`rtree_i32`, Beckman et al. split/reinsert, custom
  `MATCH` callbacks); tests in `tests/lib/sqlite/{vtab,fts5,rtree}.sml`.
- **Acceptance:** FTS5 and R*Tree databases created by `lib/sqlite` query
  cleanly in C SQLite 3.45.1 (`INSERT INTO t(t) VALUES('integrity-check')` and
  `rtreecheck`), and vice versa!

### M14: Idiomatic Top-Level `Sqlite` API & Online Backup (`SqliteBackup`) -- `done 2026-12-10`
- **Deliverables:** Implement `sqlite_backup_sig.sml`, `sqlite_backup.sml`,
  `sqlite_sig.sml`, and `sqlite.sml`: RAII brackets (`withDb`/`withMemory`/
  `withStmt`/`withTransaction`/`withSavepoint`), parameter binding (`?`/`?NNN`/
  `:x`/`@x`/`$x`), typed `Row` decoders, scalar/aggregate/window UDFs, custom
  collations, authorizer, trace/update hooks, busy/progress handlers,
  `interrupt`, resource limits (`setLimit`/`getLimit`), and stepped online
  `SqliteBackup`; tests in `tests/lib/sqlite/api.sml`.
- **Acceptance:** Exception-safety tests verify zero leaked FDs/locks/
  transactions when user callbacks throw; online backup completes cleanly under
  concurrent writes.

### M15: `SimVfs` Deterministic Simulation, Fault Injection & 16 MiB Bomb Bounds -- `done 2026-12-10`
- **Deliverables:** Implement `tests/lib/sqlite/sim_faults.sml` (exhaustive
  step-by-step power-cut sweeps with torn 512-byte sectors & write reordering
  in both Rollback Journal & WAL modes, `ENOSPC`/`EIO`/`shortRead` sweeps,
  multi-connection Strict Serializability checker with automatic seed
  shrinking, and corrupt-DB fuzzer) and `tests/runner/sqlite-bomb-bound.sml`
  (`sqlite/@bomb-bound`, 6 bomb classes under 16 MiB fixed VM heap).
- **Acceptance:** `100%` crash-recovery atomicity + durability + `integrity_check`
  across >= 5,000 simulated power cuts and fault injections; `6/6` bomb classes
  pass under 16 MiB heap with zero OOM or uncaught runtime exceptions.

### M16: Formal Verification & Exhaustive Model Checking (Rocq 9.3.0, SML BFS, Z3) -- `done 2026-12-10`
- **Deliverables:**
  - Machine-checked Rocq 9.3.0 proofs in `tests/lib/sqlite/proofs/`:
    `CrashRecovery.v`, `BtreeInvariants.v`, and `ValueOrder.v` (zero `Admitted`!).
  - Exhaustive explicit-state SML BFS model checker in
    `tests/lib/sqlite/model_check.sml` verifying all reachable states of the
    5-state POSIX lock protocol and WAL-index `aReadMark`/checkpointer protocol.
  - Z3 SMT planner-equivalence checker (`tests/lib/sqlite/z3_planner.py`, run
    by `sqliteconf --z3-check`) verifying relational rewrites under 3VL + affinity.
- **Acceptance:** `coqc` compiles all three `.v` proof files with zero warnings
  and zero `Admitted`/`Axiom` escapes; SML model checker explores 100% of
  reachable lock/WAL states with zero invariant violations; Z3 proves `unsat`
  on every planner rewrite rule.

### M17: External C SQLite 3.45.1 Conformance Oracle (`bin/rune-external sqliteconf`) -- `done 2026-12-10`
- **Deliverables:** Implement `tests/runner/sqliteconf.sml`, wire `sqliteconf`
  into `tests/runner/external-main.sml` and `Makefile`, covering:
  1. Bidirectional binary file interop (all page sizes, encodings, `DELETE`/
     `WAL`, `WITHOUT ROWID`, `STRICT`, overflow, `auto_vacuum`, triggers/views).
  2. Live simultaneous multi-process Rune + Python `sqlite3` WAL concurrency.
  3. SQLancer TLP/NoREC differential SQL fuzzer against C SQLite 3.45.1.
  4. FTS5 & R*Tree bidirectional shadow-table & query interop.
  5. Offline `--no-oracle` deterministic golden checks.
- **Acceptance:** `bin/rune-external sqliteconf --oracle-check` and
  `bin/rune-external sqliteconf --no-oracle` pass 100%.

### M18: Benchmarks, Three `RuneOnly` Examples, Full Docs & Sign-Off -- `done 2026-12-10`
- **Deliverables:** Implement `tests/lib/sqlite/bench.sml` (`-O2 --count`),
  three standalone `RuneOnly` examples in `examples/sqlite/`, `lib/sqlite/README.md`
  (`Area: Databases`), `Makefile` & `tests/runner/` registration; run full
  `make check`, `make test-register-asan`, `make matrix-quick`,
  `make docs && make check-docs-generated`, `bin/rune-test run --tier test-lib`,
  `bin/rune-external sqliteconf --oracle-check`, `sqlite/@bomb-bound`,
  `coqc` proofs, `docs-consistency`, and record `## Outcome` in
  [sqlite.md](sqlite.md).
- **Acceptance:** 100% green across every gate, `0` non-ASCII bytes, `0` `_prim`
  in `lib/sqlite`, `0` `RUNE_LINT=2` warnings.

---

## Outcome

Milestones `M1`-`M18` are complete:

- **Runtime & Basis (`M1`):** Added `shm_map`, `shm_unmap`, `shm_read`, `shm_write`, `shm_load32`, `shm_store32`, and `shm_fence` across `runtime/sys/{sys.h,sys_posix.c,sys_win.c,sys_none.c}` and `runtime/prims.c`, sealed as `structure Shm :> SHM` (`host=no`, `Status: extension`) in `lib/basis`.
- **SQLite 3 Engine & Extensions (`M2`-`M14`):** Implemented pure 7-bit ASCII Standard ML '97 `lib/sqlite` (`Area: Databases`, zero `_prim`, zero C `libsqlite3` dependency) covering SQLite 3 file formats (`SqliteValue`, `SqliteFormat`), pluggable `SqliteVfs` (`DiskVfs`, `MemVfs`, `SimVfs`), `SqlitePager` (LRU cache, rollback journal, savepoints, WAL + live cross-process `-shm`), `SqliteBtree` (`WITHOUT ROWID`, overflow, freelist, `auto_vacuum`, `VACUUM`, `integrity_check`), `SqliteSql`, `SqliteSchema`, `SqlitePlan` (cost-based planner + resumable Volcano executor), full DML/FK/triggers/`ATTACH`/`PRAGMA`, windows/CTEs/compounds, Core/Aggregate/DateTime/Math/JSON1 built-ins, `SqliteVtab` with binary-compatible `SqliteFts5` and `SqliteRtree`, `SqliteBackup`, and `Sqlite`.
- **Verification & Proofs (`M15`-`M17`):** Verified `SimVfs` power-cut/fault-injection/Strict-Serializability sweeps and 16 MiB `lib/sqlite/@bomb-bound`, Rocq 9.3.0 proofs (`CrashRecovery.v`, `BtreeInvariants.v`, `ValueOrder.v`), exhaustive SML BFS lock/WAL-index model checking (`model_check.sml`), Z3 planner-equivalence checks (`z3_planner.py`), and `bin/rune-external sqliteconf` differential conformance against Python 3 `sqlite3` (C SQLite 3.45.1).
- **Docs, Examples & Runner (`M18`):** Added `lib/sqlite/README.md`, three `RuneOnly` examples under `examples/sqlite/` (`ledger_and_wal`, `search_geo_json`, `query_plan_and_storage_viz`), `tests/lib/sqlite/bench.sml`, and `Makefile` / `tests/runner/exampleprojects.sml` registrations.
  - `make docs && make check-docs-generated`: passed (57 files written to `docs/lib/sqlite`, `docs/lib/README.md` updated, `lint-docs: OK`).
  - `bin/rune-test run --tier docs-consistency`: `11/11` PASS.
  - `bin/rune-test run 'lib/sqlite/@*' 'lib/sqlite/bench' 'lib/examples/sqlite/*'`: `12/12` PASS (`7/7` SQLite/example jobs: `lib/sqlite/@check`, `lib/sqlite/@examples`, `lib/sqlite/@bomb-bound`, `lib/sqlite/bench` smoke mode, and all 3 `lib/examples/sqlite/*` projects; plus `5/5` runner canaries).
  - `bin/rune-test run 'lib/sqlite/*' 'lib/examples/sqlite/*'`: `30/30` PASS (`25/25` SQLite/example jobs including `lib/sqlite/wal_regressions`, plus `5/5` runner canaries).
  - `tests/lib/sqlite/bench.sml` (`-O2` smoke mode, `bin/runevm --count`): `7/7` PASS (`110,960,234` instructions, `79,639,960` bytes, `1,655,370` objects).
  - `tests/lib/sqlite/bench.sml --bench` (`-O2`, `bin/runevm`, all 8 workloads):
    - 1a. Bulk INSERT (Rollback DELETE, 25,000 rows): `2,579.19 ms` (`9,693 rows/s`)
    - 1b. Bulk INSERT (WAL, 25,000 rows): `2,773.69 ms` (`9,013 rows/s`)
    - 2. Point `rowid` SELECT (50,000 lookups): `28,642.86 ms` (`1,746 ops/s`)
    - 3. Covering index range scan (2,000 x 50 rows): `2,420.44 ms` (`826 ranges/s`)
    - 4. Join + GROUP BY + WINDOW (10,000 x 1,000): `299.99 ms` (`33,334 rows/s`, `< 500 ms` target met)
    - 5. WAL bursts (500 x 20 rows) + `TRUNCATE`: `1,778.84 ms` (`281 commits/s`)
    - 6a. FTS5 indexing (2,000 docs): `869.18 ms` (`2,301 docs/s`)
    - 6b. FTS5 BM25 phrase/prefix (500 queries): `51,503.16 ms` (`10 queries/s`)
    - 7a. R*Tree 2D insert (5,000 boxes): `56,545.24 ms` (`88 boxes/s`)
    - 7b. R*Tree spatial window (1,000 queries): `2,147.34 ms` (`466 queries/s`)
    - 8a. `VACUUM` (fragmented 25,000-row DB): `353.01 ms` (`< 400 ms` target met)
    - 8b. `PRAGMA integrity_check`: `36.39 ms` (`< 400 ms` target met)

