# signature SQLITE_VTAB

[SQLite 3 database engine](../README.md) &rsaquo; Databases &rsaquo; **SQLITE_VTAB**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/sqlite/sqlite\_vtab\_sig.sml](../../../../lib/sqlite/sqlite_vtab_sig.sml) |

## Synopsis

```sml
signature SQLITE_VTAB
structure SqliteVtab :> SQLITE_VTAB
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SqliteVtab`](../str/SqliteVtab.md) | Virtual Table (`VTAB`) protocol and internal per-connection module registry. | [lib/sqlite/sqlite\_vtab.sml](../../../../lib/sqlite/sqlite_vtab.sml) |

Virtual Table (`VTAB`) protocol for table-valued functions and custom
storage engines (including built-in `FTS5`, `R*Tree`, `json_each`, and `json_tree`).

## Interface

<pre>
signature SQLITE_VTAB =
sig
  datatype <a href="#type-constraint_op">constraint_op</a> =
      <a href="#con-eq">Eq</a>
    | <a href="#con-gt">Gt</a>
    | <a href="#con-le">Le</a>
    | <a href="#con-lt">Lt</a>
    | <a href="#con-ge">Ge</a>
    | <a href="#con-match">Match</a>
    | <a href="#con-like">Like</a>
    | <a href="#con-glob">Glob</a>
    | <a href="#con-regexp">Regexp</a>
    | <a href="#con-ne">Ne</a>
    | <a href="#con-isnot">IsNot</a>
    | <a href="#con-isnotnull">IsNotNull</a>
    | <a href="#con-isnull">IsNull</a>
    | <a href="#con-is">Is</a>
    | <a href="#con-limit">Limit</a>
    | <a href="#con-offset">Offset</a>
  type <a href="#type-index_constraint">index_constraint</a> =
    {<a href="#fld-index_constraint.col">col</a> : int,
     <a href="#fld-index_constraint.cop">cOp</a> : constraint_op,
     <a href="#fld-index_constraint.usable">usable</a> : bool}
  type <a href="#type-order_by_term">order_by_term</a> =
    {<a href="#fld-order_by_term.col">col</a> : int,
     <a href="#fld-order_by_term.desc">desc</a> : bool}
  type <a href="#type-index_info">index_info</a> =
    {<a href="#fld-index_info.constraints">constraints</a> : index_constraint list,
     <a href="#fld-index_info.orderby">orderBy</a> : order_by_term list,
     <a href="#fld-index_info.colused">colUsed</a> : Word64.word}
  type <a href="#type-constraint_usage">constraint_usage</a> =
    {<a href="#fld-constraint_usage.argvindex">argvIndex</a> : int option,
     <a href="#fld-constraint_usage.omit">omit</a> : bool}
  type <a href="#type-index_plan">index_plan</a> =
    {<a href="#fld-index_plan.usage">usage</a> : constraint_usage list,
     <a href="#fld-index_plan.idxnum">idxNum</a> : int,
     <a href="#fld-index_plan.idxstr">idxStr</a> : string,
     <a href="#fld-index_plan.orderbyconsumed">orderByConsumed</a> : bool,
     <a href="#fld-index_plan.estimatedcost">estimatedCost</a> : real,
     <a href="#fld-index_plan.estimatedrows">estimatedRows</a> : Int64.int,
     <a href="#fld-index_plan.unique">unique</a> : bool}
  datatype <a href="#type-update_op">update_op</a> =
      <a href="#con-vtabdelete">VtabDelete</a> of Int64.int
    | <a href="#con-vtabinsert">VtabInsert</a> of {<a href="#fld-vtabinsert.rowid">rowid</a> : Int64.int option, <a href="#fld-vtabinsert.values">values</a> : SqliteValue.value list}
    | <a href="#con-vtabupdate">VtabUpdate</a> of {<a href="#fld-vtabupdate.oldrowid">oldRowid</a> : Int64.int, <a href="#fld-vtabupdate.newrowid">newRowid</a> : Int64.int, <a href="#fld-vtabupdate.values">values</a> : SqliteValue.value list}
  type <a href="#type-cursor">cursor</a> =
    {<a href="#fld-cursor.filter">filter</a> : int * string * SqliteValue.value list -&gt; unit,
     <a href="#fld-cursor.next">next</a> : unit -&gt; unit,
     <a href="#fld-cursor.eof">eof</a> : unit -&gt; bool,
     <a href="#fld-cursor.column">column</a> : int -&gt; SqliteValue.value,
     <a href="#fld-cursor.rowid">rowid</a> : unit -&gt; Int64.int,
     <a href="#fld-cursor.close">close</a> : unit -&gt; unit}
  type <a href="#type-vtab">vtab</a> =
    {<a href="#fld-vtab.schemasql">schemaSql</a> : string,
     <a href="#fld-vtab.bestindex">bestIndex</a> : index_info -&gt; index_plan,
     <a href="#fld-vtab.opencursor">openCursor</a> : unit -&gt; cursor,
     <a href="#fld-vtab.update">update</a> : (update_op -&gt; Int64.int) option,
     <a href="#fld-vtab.begintx">beginTx</a> : (unit -&gt; unit) option,
     <a href="#fld-vtab.synctx">syncTx</a> : (unit -&gt; unit) option,
     <a href="#fld-vtab.committx">commitTx</a> : (unit -&gt; unit) option,
     <a href="#fld-vtab.rollbacktx">rollbackTx</a> : (unit -&gt; unit) option,
     <a href="#fld-vtab.savepoint">savepoint</a> : (int -&gt; unit) option,
     <a href="#fld-vtab.release">release</a> : (int -&gt; unit) option,
     <a href="#fld-vtab.rollbackto">rollbackTo</a> : (int -&gt; unit) option,
     <a href="#fld-vtab.rename">rename</a> : (string -&gt; unit) option,
     <a href="#fld-vtab.disconnect">disconnect</a> : unit -&gt; unit,
     <a href="#fld-vtab.destroy">destroy</a> : unit -&gt; unit}
  type <a href="#type-exec_sql">exec_sql</a> = string * SqliteValue.value list -&gt; SqliteValue.value list list
  type <a href="#type-module_impl">module_impl</a> =
    {<a href="#fld-module_impl.create">create</a> : (exec_sql * string * string * string list -&gt; vtab) option,
     <a href="#fld-module_impl.connect">connect</a> : exec_sql * string * string * string list -&gt; vtab}
  val <a href="#val-readonlymodule">readOnlyModule</a> : (exec_sql * string * string * string list -&gt; vtab) -&gt; module_impl
end
</pre>

### <a name="type-constraint_op"></a>`constraint_op`

```sml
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
```

Planner constraint operators pushed down to `bestIndex`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-eq"></a>`Eq` |  |  |
| <a name="con-gt"></a>`Gt` |  |  |
| <a name="con-le"></a>`Le` |  |  |
| <a name="con-lt"></a>`Lt` |  |  |
| <a name="con-ge"></a>`Ge` |  |  |
| <a name="con-match"></a>`Match` |  |  |
| <a name="con-like"></a>`Like` |  |  |
| <a name="con-glob"></a>`Glob` |  |  |
| <a name="con-regexp"></a>`Regexp` |  |  |
| <a name="con-ne"></a>`Ne` |  |  |
| <a name="con-isnot"></a>`IsNot` |  |  |
| <a name="con-isnotnull"></a>`IsNotNull` |  |  |
| <a name="con-isnull"></a>`IsNull` |  |  |
| <a name="con-is"></a>`Is` |  |  |
| <a name="con-limit"></a>`Limit` |  |  |
| <a name="con-offset"></a>`Offset` |  |  |

### <a name="type-index_constraint"></a>`index_constraint`

```sml
type index_constraint =
  {col : int,
   cOp : constraint_op,
   usable : bool}
```

A single planner `WHERE` constraint on column `col`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-index_constraint.col"></a>`col` | `int` |  |
| <a name="fld-index_constraint.cop"></a>`cOp` | `constraint_op` |  |
| <a name="fld-index_constraint.usable"></a>`usable` | `bool` |  |

### <a name="type-order_by_term"></a>`order_by_term`

```sml
type order_by_term =
  {col : int,
   desc : bool}
```

A requested `ORDER BY` column from the planner.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-order_by_term.col"></a>`col` | `int` |  |
| <a name="fld-order_by_term.desc"></a>`desc` | `bool` |  |

### <a name="type-index_info"></a>`index_info`

```sml
type index_info =
  {constraints : index_constraint list,
   orderBy : order_by_term list,
   colUsed : Word64.word}
```

Input passed to a virtual table's `bestIndex` method.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-index_info.constraints"></a>`constraints` | `index_constraint list` |  |
| <a name="fld-index_info.orderby"></a>`orderBy` | `order_by_term list` |  |
| <a name="fld-index_info.colused"></a>`colUsed` | `Word64.word` |  |

### <a name="type-constraint_usage"></a>`constraint_usage`

```sml
type constraint_usage =
  {argvIndex : int option,
   omit : bool}
```

Per-constraint disposition chosen by `bestIndex`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-constraint_usage.argvindex"></a>`argvIndex` | `int option` |  |
| <a name="fld-constraint_usage.omit"></a>`omit` | `bool` |  |

### <a name="type-index_plan"></a>`index_plan`

```sml
type index_plan =
  {usage : constraint_usage list,
   idxNum : int,
   idxStr : string,
   orderByConsumed : bool,
   estimatedCost : real,
   estimatedRows : Int64.int,
   unique : bool}
```

Query plan returned by `bestIndex` to the cost-based planner.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-index_plan.usage"></a>`usage` | `constraint_usage list` |  |
| <a name="fld-index_plan.idxnum"></a>`idxNum` | `int` |  |
| <a name="fld-index_plan.idxstr"></a>`idxStr` | `string` |  |
| <a name="fld-index_plan.orderbyconsumed"></a>`orderByConsumed` | `bool` |  |
| <a name="fld-index_plan.estimatedcost"></a>`estimatedCost` | `real` |  |
| <a name="fld-index_plan.estimatedrows"></a>`estimatedRows` | `Int64.int` |  |
| <a name="fld-index_plan.unique"></a>`unique` | `bool` |  |

### <a name="type-update_op"></a>`update_op`

```sml
datatype update_op =
    VtabDelete of Int64.int
  | VtabInsert of {rowid : Int64.int option, values : SqliteValue.value list}
  | VtabUpdate of {oldRowid : Int64.int, newRowid : Int64.int, values : SqliteValue.value list}
```

Mutation request passed to a writable virtual table's `update` method.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-vtabdelete"></a>`VtabDelete` | `Int64.int` |  |
| <a name="con-vtabinsert"></a>`VtabInsert` | `{rowid : Int64.int option, values : SqliteValue.value list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-vtabinsert.rowid"></a>`rowid` | `Int64.int option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-vtabinsert.values"></a>`values` | `SqliteValue.value list` |  |
| <a name="con-vtabupdate"></a>`VtabUpdate` | `{oldRowid : Int64.int, newRowid : Int64.int, values : SqliteValue.value list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-vtabupdate.oldrowid"></a>`oldRowid` | `Int64.int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-vtabupdate.newrowid"></a>`newRowid` | `Int64.int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-vtabupdate.values"></a>`values` | `SqliteValue.value list` |  |

### <a name="type-cursor"></a>`cursor`

```sml
type cursor =
  {filter : int * string * SqliteValue.value list -> unit,
   next : unit -> unit,
   eof : unit -> bool,
   column : int -> SqliteValue.value,
   rowid : unit -> Int64.int,
   close : unit -> unit}
```

Pull-based scan cursor over a virtual table instance.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cursor.filter"></a>`filter` | `int * string * SqliteValue.value list -> unit` |  |
| <a name="fld-cursor.next"></a>`next` | `unit -> unit` |  |
| <a name="fld-cursor.eof"></a>`eof` | `unit -> bool` |  |
| <a name="fld-cursor.column"></a>`column` | `int -> SqliteValue.value` |  |
| <a name="fld-cursor.rowid"></a>`rowid` | `unit -> Int64.int` |  |
| <a name="fld-cursor.close"></a>`close` | `unit -> unit` |  |

### <a name="type-vtab"></a>`vtab`

```sml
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
```

Live virtual table instance bound to a schema table name.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-vtab.schemasql"></a>`schemaSql` | `string` |  |
| <a name="fld-vtab.bestindex"></a>`bestIndex` | `index_info -> index_plan` |  |
| <a name="fld-vtab.opencursor"></a>`openCursor` | `unit -> cursor` |  |
| <a name="fld-vtab.update"></a>`update` | `(update_op -> Int64.int) option` |  |
| <a name="fld-vtab.begintx"></a>`beginTx` | `(unit -> unit) option` |  |
| <a name="fld-vtab.synctx"></a>`syncTx` | `(unit -> unit) option` |  |
| <a name="fld-vtab.committx"></a>`commitTx` | `(unit -> unit) option` |  |
| <a name="fld-vtab.rollbacktx"></a>`rollbackTx` | `(unit -> unit) option` |  |
| <a name="fld-vtab.savepoint"></a>`savepoint` | `(int -> unit) option` |  |
| <a name="fld-vtab.release"></a>`release` | `(int -> unit) option` |  |
| <a name="fld-vtab.rollbackto"></a>`rollbackTo` | `(int -> unit) option` |  |
| <a name="fld-vtab.rename"></a>`rename` | `(string -> unit) option` |  |
| <a name="fld-vtab.disconnect"></a>`disconnect` | `unit -> unit` |  |
| <a name="fld-vtab.destroy"></a>`destroy` | `unit -> unit` |  |

### <a name="type-exec_sql"></a>`exec_sql`

```sml
type exec_sql = string * SqliteValue.value list -> SqliteValue.value list list
```

Callback allowing shadow-table virtual modules to execute internal SQL.

### <a name="type-module_impl"></a>`module_impl`

```sml
type module_impl =
  {create : (exec_sql * string * string * string list -> vtab) option,
   connect : exec_sql * string * string * string list -> vtab}
```

Registered virtual table module factory (`xCreate` and `xConnect`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-module_impl.create"></a>`create` | `(exec_sql * string * string * string list -> vtab) option` |  |
| <a name="fld-module_impl.connect"></a>`connect` | `exec_sql * string * string * string list -> vtab` |  |

### <a name="val-readonlymodule"></a>`readOnlyModule`

```sml
val readOnlyModule : (exec_sql * string * string * string list -> vtab) -> module_impl
```

`readOnlyModule connect` constructs an eponymous read-only module
(where `create = NONE`).

---

<sub>Generated by runedoc from lib/sqlite/sqlite\_vtab\_sig.sml; do not edit.</sub>
