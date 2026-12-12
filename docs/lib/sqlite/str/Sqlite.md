# structure Sqlite

[SQLite 3 database engine](../README.md) &rsaquo; Databases &rsaquo; [Structures](../structures.md) &rsaquo; **Sqlite**

|  |  |
| --- | --- |
| Signature | [`SQLITE`](../sig/SQLITE.md) |
| Status | required |
| Members | 76 |
| Tests | not listed |
| Source | [lib/sqlite/sqlite.sml](../../../../lib/sqlite/sqlite.sml) |

## Synopsis

```sml
structure Sqlite :> SQLITE
```

Idiomatic Standard ML '97 SQLite 3 database engine API: connections,
prepared statements, typed row decoders, exception-safe transactions and
savepoints, UDFs, collations, virtual tables, authorizer, hooks, and backup.

## Members

What each means is on [`SQLITE`](../sig/SQLITE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`auth_action`](../sig/SQLITE.md#type-auth_action) | `AuthCreateTable` &#124; `AuthCreateIndex` &#124; `AuthCreateView` &#124; `AuthCreateTrigger` &#124; `AuthDropTable` &#124; `AuthDropIndex` &#124; `AuthDropView` &#124; `AuthDropTrigger` &#124; `AuthInsert` &#124; `AuthUpdate` &#124; `AuthDelete` &#124; `AuthSelect` &#124; `AuthRead` &#124; `AuthPragma` &#124; `AuthTransaction` &#124; `AuthAttach` &#124; `AuthDetach` &#124; `AuthAlterTable` &#124; `AuthReindex` &#124; `AuthAnalyze` &#124; `AuthFunction` &#124; `AuthSavepoint` &#124; `AuthRecursive` |
| datatype | [`auth_result`](../sig/SQLITE.md#type-auth_result) | `AuthOk` &#124; `AuthDeny` &#124; `AuthIgnore` |
| type | [`db`](../sig/SQLITE.md#type-db) | *a type of its own* |
| datatype | [`error_code`](../sig/SQLITE.md#type-error_code) | `ErrError` &#124; `ErrInternal` &#124; `ErrPerm` &#124; `ErrAbort` &#124; `ErrBusy` &#124; `ErrLocked` &#124; `ErrNoMem` &#124; `ErrReadOnly` &#124; `ErrInterrupt` &#124; `ErrIoErr` &#124; `ErrCorrupt` &#124; `ErrNotFound` &#124; `ErrFull` &#124; `ErrCantOpen` &#124; `ErrProtocol` &#124; `ErrSchema` &#124; `ErrTooBig` &#124; `ErrConstraint` &#124; `ErrMismatch` &#124; `ErrMisuse` &#124; `ErrRange` &#124; `ErrNotADb` &#124; `ErrAuth` &#124; `ErrFormat` |
| type | [`error_info`](../sig/SQLITE.md#type-error_info) | `{code : error_code, extendedCode : int, message : string, offset : int option, sql : string option}` |
| datatype | [`limit_kind`](../sig/SQLITE.md#type-limit_kind) | `LimitLength` &#124; `LimitSqlLength` &#124; `LimitColumn` &#124; `LimitExprDepth` &#124; `LimitCompoundSelect` &#124; `LimitVdbeOp` &#124; `LimitFunctionArg` &#124; `LimitAttached` &#124; `LimitLikePatternLength` &#124; `LimitVariableNumber` &#124; `LimitTriggerDepth` |
| type | [`open_options`](../sig/SQLITE.md#type-open_options) | `{busyTimeoutMs : int option, cachePages : int option, create : bool, readOnly : bool, uri : bool, vfs : SqliteVfs.vfs option}` |
| type | [`row`](../sig/SQLITE.md#type-row) | *a type of its own* |
| type | [`stmt`](../sig/SQLITE.md#type-stmt) | *a type of its own* |
| datatype | [`update_kind`](../sig/SQLITE.md#type-update_kind) | `UpdateInsert` &#124; `UpdateUpdate` &#124; `UpdateDelete` |
| exception | [`SqliteError`](../sig/SQLITE.md#exn-sqliteerror) | `of error_info` |
| val | [`backupTo`](../sig/SQLITE.md#val-backupto) | `{dest : db, pagesPerStep : int, src : db} -> unit` |
| val | [`bind`](../sig/SQLITE.md#val-bind) | `stmt * int * SqliteValue.value -> unit` |
| val | [`bindAll`](../sig/SQLITE.md#val-bindall) | `stmt * SqliteValue.value list -> unit` |
| val | [`bindBlob`](../sig/SQLITE.md#val-bindblob) | `stmt * int * Word8Vector.vector -> unit` |
| val | [`bindInt`](../sig/SQLITE.md#val-bindint) | `stmt * int * int -> unit` |
| val | [`bindInt64`](../sig/SQLITE.md#val-bindint64) | `stmt * int * Int64.int -> unit` |
| val | [`bindNamed`](../sig/SQLITE.md#val-bindnamed) | `stmt * string * SqliteValue.value -> unit` |
| val | [`bindNull`](../sig/SQLITE.md#val-bindnull) | `stmt * int -> unit` |
| val | [`bindReal`](../sig/SQLITE.md#val-bindreal) | `stmt * int * real -> unit` |
| val | [`bindText`](../sig/SQLITE.md#val-bindtext) | `stmt * int * string -> unit` |
| val | [`changes`](../sig/SQLITE.md#val-changes) | `db -> Int64.int` |
| val | [`clearBindings`](../sig/SQLITE.md#val-clearbindings) | `stmt -> unit` |
| val | [`close`](../sig/SQLITE.md#val-close) | `db -> unit` |
| val | [`colBlob`](../sig/SQLITE.md#val-colblob) | `row * int -> Word8Vector.vector` |
| val | [`colByName`](../sig/SQLITE.md#val-colbyname) | `row * string -> SqliteValue.value` |
| val | [`colInt`](../sig/SQLITE.md#val-colint) | `row * int -> int` |
| val | [`colInt64`](../sig/SQLITE.md#val-colint64) | `row * int -> Int64.int` |
| val | [`colOpt`](../sig/SQLITE.md#val-colopt) | `(row * int -> 'a) -> row * int -> 'a option` |
| val | [`colReal`](../sig/SQLITE.md#val-colreal) | `row * int -> real` |
| val | [`colText`](../sig/SQLITE.md#val-coltext) | `row * int -> string` |
| val | [`colValue`](../sig/SQLITE.md#val-colvalue) | `row * int -> SqliteValue.value` |
| val | [`columnCount`](../sig/SQLITE.md#val-columncount) | `stmt -> int` |
| val | [`columnName`](../sig/SQLITE.md#val-columnname) | `stmt * int -> string` |
| val | [`columnValues`](../sig/SQLITE.md#val-columnvalues) | `row -> SqliteValue.value list` |
| val | [`createAggregateFn`](../sig/SQLITE.md#val-createaggregatefn) | `db * {arity : int option, deterministic : bool, name : string} * (unit -> {final : unit -> SqliteValue.value, step : SqliteValue.value list -> unit}) -> unit` |
| val | [`createCollation`](../sig/SQLITE.md#val-createcollation) | `db * string * (string * string -> order) -> unit` |
| val | [`createScalarFn`](../sig/SQLITE.md#val-createscalarfn) | `db * {arity : int option, deterministic : bool, name : string} * (SqliteValue.value list -> SqliteValue.value) -> unit` |
| val | [`createWindowFn`](../sig/SQLITE.md#val-createwindowfn) | `db * {arity : int option, deterministic : bool, name : string} * (unit -> {final : unit -> SqliteValue.value, inverse : SqliteValue.value list -> unit, step : SqliteValue.value list -> unit, value : unit -> SqliteValue.value}) -> unit` |
| val | [`defaultOpenOptions`](../sig/SQLITE.md#val-defaultopenoptions) | `open_options` |
| val | [`exec`](../sig/SQLITE.md#val-exec) | `db * string -> unit` |
| val | [`execParams`](../sig/SQLITE.md#val-execparams) | `db * string * SqliteValue.value list -> unit` |
| val | [`explainQueryPlan`](../sig/SQLITE.md#val-explainqueryplan) | `db * string -> {detail : string, id : int, notused : int, parent : int} list` |
| val | [`finalize`](../sig/SQLITE.md#val-finalize) | `stmt -> unit` |
| val | [`fold`](../sig/SQLITE.md#val-fold) | `(row * 'a -> 'a) -> 'a -> stmt -> 'a` |
| val | [`getLimit`](../sig/SQLITE.md#val-getlimit) | `db * limit_kind -> int` |
| val | [`inTransaction`](../sig/SQLITE.md#val-intransaction) | `db -> bool` |
| val | [`interrupt`](../sig/SQLITE.md#val-interrupt) | `db -> unit` |
| val | [`lastInsertRowid`](../sig/SQLITE.md#val-lastinsertrowid) | `db -> Int64.int` |
| val | [`openDb`](../sig/SQLITE.md#val-opendb) | `string -> db` |
| val | [`openMemory`](../sig/SQLITE.md#val-openmemory) | `unit -> db` |
| val | [`openWith`](../sig/SQLITE.md#val-openwith) | `string * open_options -> db` |
| val | [`prepare`](../sig/SQLITE.md#val-prepare) | `db * string -> stmt` |
| val | [`query`](../sig/SQLITE.md#val-query) | `db * string * SqliteValue.value list -> row list` |
| val | [`queryOne`](../sig/SQLITE.md#val-queryone) | `db * string * SqliteValue.value list -> row option` |
| val | [`registerFts5Tokenizer`](../sig/SQLITE.md#val-registerfts5tokenizer) | `db * {name : string, tokenize : string -> {colocated : bool, endByte : int, startByte : int, text : string} list} -> unit` |
| val | [`registerModule`](../sig/SQLITE.md#val-registermodule) | `db * string * {connect : (string * SqliteValue.value list -> SqliteValue.value list list) * string * string * string list -> {beginTx : (unit -> unit) option, bestIndex : {colUsed : Word64.word, constraints : {cOp : SqliteVtab.constraint_op, col : int, usable : bool} list, orderBy : {col : int, desc : bool} list} -> {estimatedCost : real, estimatedRows : Int64.int, idxNum : int, idxStr : string, orderByConsumed : bool, unique : bool, usage : {argvIndex : int option, omit : bool} list}, commitTx : (unit -> unit) option, destroy : unit -> unit, disconnect : unit -> unit, openCursor : unit -> {close : unit -> unit, column : int -> SqliteValue.value, eof : unit -> bool, filter : int * string * SqliteValue.value list -> unit, next : unit -> unit, rowid : unit -> Int64.int}, release : (int -> unit) option, rename : (string -> unit) option, rollbackTo : (int -> unit) option, rollbackTx : (unit -> unit) option, savepoint : (int -> unit) option, schemaSql : string, syncTx : (unit -> unit) option, update : (SqliteVtab.update_op -> Int64.int) option}, create : ((string * SqliteValue.value list -> SqliteValue.value list list) * string * string * string list -> {beginTx : (unit -> unit) option, bestIndex : {colUsed : Word64.word, constraints : {cOp : SqliteVtab.constraint_op, col : int, usable : bool} list, orderBy : {col : int, desc : bool} list} -> {estimatedCost : real, estimatedRows : Int64.int, idxNum : int, idxStr : string, orderByConsumed : bool, unique : bool, usage : {argvIndex : int option, omit : bool} list}, commitTx : (unit -> unit) option, destroy : unit -> unit, disconnect : unit -> unit, openCursor : unit -> {close : unit -> unit, column : int -> SqliteValue.value, eof : unit -> bool, filter : int * string * SqliteValue.value list -> unit, next : unit -> unit, rowid : unit -> Int64.int}, release : (int -> unit) option, rename : (string -> unit) option, rollbackTo : (int -> unit) option, rollbackTx : (unit -> unit) option, savepoint : (int -> unit) option, schemaSql : string, syncTx : (unit -> unit) option, update : (SqliteVtab.update_op -> Int64.int) option}) option} -> unit` |
| val | [`registerRtreeGeom`](../sig/SQLITE.md#val-registerrtreegeom) | `db * string * (SqliteValue.value list * (real * real) list -> SqliteRtree.geom_test) -> unit` |
| val | [`reset`](../sig/SQLITE.md#val-reset) | `stmt -> unit` |
| val | [`schema`](../sig/SQLITE.md#val-schema) | `db -> SqliteSchema.catalog` |
| val | [`setAuthorizer`](../sig/SQLITE.md#val-setauthorizer) | `db * ({action : auth_action, arg1 : string option, arg2 : string option, dbName : string option, triggerOrView : string option} -> auth_result) option -> unit` |
| val | [`setBusyHandler`](../sig/SQLITE.md#val-setbusyhandler) | `db * (int -> bool) option -> unit` |
| val | [`setBusyTimeout`](../sig/SQLITE.md#val-setbusytimeout) | `db * int -> unit` |
| val | [`setLimit`](../sig/SQLITE.md#val-setlimit) | `db * limit_kind * int -> int` |
| val | [`setProgressHandler`](../sig/SQLITE.md#val-setprogresshandler) | `db * int * (unit -> bool) option -> unit` |
| val | [`setTraceHook`](../sig/SQLITE.md#val-settracehook) | `db * (string -> unit) option -> unit` |
| val | [`setUpdateHook`](../sig/SQLITE.md#val-setupdatehook) | `db * ({dbName : string, kind : update_kind, rowid : Int64.int, tableName : string} -> unit) option -> unit` |
| val | [`step`](../sig/SQLITE.md#val-step) | `stmt -> row option` |
| val | [`stepAll`](../sig/SQLITE.md#val-stepall) | `stmt -> row list` |
| val | [`totalChanges`](../sig/SQLITE.md#val-totalchanges) | `db -> Int64.int` |
| val | [`version`](../sig/SQLITE.md#val-version) | `string` |
| val | [`withDb`](../sig/SQLITE.md#val-withdb) | `string -> (db -> 'a) -> 'a` |
| val | [`withMemory`](../sig/SQLITE.md#val-withmemory) | `(db -> 'a) -> 'a` |
| val | [`withSavepoint`](../sig/SQLITE.md#val-withsavepoint) | `db -> string -> (db -> 'a) -> 'a` |
| val | [`withStmt`](../sig/SQLITE.md#val-withstmt) | `db * string -> (stmt -> 'a) -> 'a` |
| val | [`withTransaction`](../sig/SQLITE.md#val-withtransaction) | `db -> SqliteSql.tx_kind -> (db -> 'a) -> 'a` |

---

<sub>Generated by runedoc from lib/sqlite/sqlite.sml; do not edit.</sub>
