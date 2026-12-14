# structure SqliteRtree

[SQLite 3 database engine](../README.md) &rsaquo; Databases &rsaquo; [Structures](../structures.md) &rsaquo; **SqliteRtree**

|  |  |
| --- | --- |
| Signature | [`SQLITE_RTREE`](../sig/SQLITE_RTREE.md) |
| Status | required |
| Members | 5 |
| Tests | not listed |
| Source | [lib/sqlite/sqlite\_rtree.sml](../../../../lib/sqlite/sqlite_rtree.sml) |

## Synopsis

```sml
structure SqliteRtree :> SQLITE_RTREE
```

SQLite R\*Tree spatial index virtual table modules (`rtree` float32 and
`rtree_i32` int32) with binary-compatible shadow tables (`%_node`,
`%_rowid`, `%_parent`), 1D to 5D bounding boxes, Beckman-Kriegel-Schneider-
Seeger (1990) R\*-tree split/reinsert, and custom `MATCH` geometry queries.

## Members

What each means is on [`SQLITE_RTREE`](../sig/SQLITE_RTREE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`bbox`](../sig/SQLITE_RTREE.md#type-bbox) | `(real * real) list` |
| type | [`geom_callback`](../sig/SQLITE_RTREE.md#type-geom_callback) | `SqliteValue.value list * bbox -> geom_test` |
| datatype | [`geom_test`](../sig/SQLITE_RTREE.md#type-geom_test) | `FullyWithin` &#124; `PartlyWithin` &#124; `NotWithin` |
| val | [`rtreeI32Module`](../sig/SQLITE_RTREE.md#val-rtreei32module) | `(string * geom_callback) list -> {connect : (string * SqliteValue.value list -> SqliteValue.value list list) * string * string * string list -> {beginTx : (unit -> unit) option, bestIndex : {colUsed : Word64.word, constraints : {cOp : SqliteVtab.constraint_op, col : int, usable : bool} list, orderBy : {col : int, desc : bool} list} -> {estimatedCost : real, estimatedRows : Int64.int, idxNum : int, idxStr : string, orderByConsumed : bool, unique : bool, usage : {argvIndex : int option, omit : bool} list}, commitTx : (unit -> unit) option, destroy : unit -> unit, disconnect : unit -> unit, openCursor : unit -> {close : unit -> unit, column : int -> SqliteValue.value, eof : unit -> bool, filter : int * string * SqliteValue.value list -> unit, next : unit -> unit, rowid : unit -> Int64.int}, release : (int -> unit) option, rename : (string -> unit) option, rollbackTo : (int -> unit) option, rollbackTx : (unit -> unit) option, savepoint : (int -> unit) option, schemaSql : string, syncTx : (unit -> unit) option, update : (SqliteVtab.update_op -> Int64.int) option}, create : ((string * SqliteValue.value list -> SqliteValue.value list list) * string * string * string list -> {beginTx : (unit -> unit) option, bestIndex : {colUsed : Word64.word, constraints : {cOp : SqliteVtab.constraint_op, col : int, usable : bool} list, orderBy : {col : int, desc : bool} list} -> {estimatedCost : real, estimatedRows : Int64.int, idxNum : int, idxStr : string, orderByConsumed : bool, unique : bool, usage : {argvIndex : int option, omit : bool} list}, commitTx : (unit -> unit) option, destroy : unit -> unit, disconnect : unit -> unit, openCursor : unit -> {close : unit -> unit, column : int -> SqliteValue.value, eof : unit -> bool, filter : int * string * SqliteValue.value list -> unit, next : unit -> unit, rowid : unit -> Int64.int}, release : (int -> unit) option, rename : (string -> unit) option, rollbackTo : (int -> unit) option, rollbackTx : (unit -> unit) option, savepoint : (int -> unit) option, schemaSql : string, syncTx : (unit -> unit) option, update : (SqliteVtab.update_op -> Int64.int) option}) option}` |
| val | [`rtreeModule`](../sig/SQLITE_RTREE.md#val-rtreemodule) | `(string * geom_callback) list -> {connect : (string * SqliteValue.value list -> SqliteValue.value list list) * string * string * string list -> {beginTx : (unit -> unit) option, bestIndex : {colUsed : Word64.word, constraints : {cOp : SqliteVtab.constraint_op, col : int, usable : bool} list, orderBy : {col : int, desc : bool} list} -> {estimatedCost : real, estimatedRows : Int64.int, idxNum : int, idxStr : string, orderByConsumed : bool, unique : bool, usage : {argvIndex : int option, omit : bool} list}, commitTx : (unit -> unit) option, destroy : unit -> unit, disconnect : unit -> unit, openCursor : unit -> {close : unit -> unit, column : int -> SqliteValue.value, eof : unit -> bool, filter : int * string * SqliteValue.value list -> unit, next : unit -> unit, rowid : unit -> Int64.int}, release : (int -> unit) option, rename : (string -> unit) option, rollbackTo : (int -> unit) option, rollbackTx : (unit -> unit) option, savepoint : (int -> unit) option, schemaSql : string, syncTx : (unit -> unit) option, update : (SqliteVtab.update_op -> Int64.int) option}, create : ((string * SqliteValue.value list -> SqliteValue.value list list) * string * string * string list -> {beginTx : (unit -> unit) option, bestIndex : {colUsed : Word64.word, constraints : {cOp : SqliteVtab.constraint_op, col : int, usable : bool} list, orderBy : {col : int, desc : bool} list} -> {estimatedCost : real, estimatedRows : Int64.int, idxNum : int, idxStr : string, orderByConsumed : bool, unique : bool, usage : {argvIndex : int option, omit : bool} list}, commitTx : (unit -> unit) option, destroy : unit -> unit, disconnect : unit -> unit, openCursor : unit -> {close : unit -> unit, column : int -> SqliteValue.value, eof : unit -> bool, filter : int * string * SqliteValue.value list -> unit, next : unit -> unit, rowid : unit -> Int64.int}, release : (int -> unit) option, rename : (string -> unit) option, rollbackTo : (int -> unit) option, rollbackTx : (unit -> unit) option, savepoint : (int -> unit) option, schemaSql : string, syncTx : (unit -> unit) option, update : (SqliteVtab.update_op -> Int64.int) option}) option}` |

---

<sub>Generated by runedoc from lib/sqlite/sqlite\_rtree.sml; do not edit.</sub>
