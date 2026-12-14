# signature SQLITE_SCHEMA

[SQLite 3 database engine](../README.md) &rsaquo; Databases &rsaquo; **SQLITE_SCHEMA**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/sqlite/sqlite\_schema\_sig.sml](../../../../lib/sqlite/sqlite_schema_sig.sml) |

## Synopsis

```sml
signature SQLITE_SCHEMA
structure SqliteSchema : SQLITE_SCHEMA
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SqliteSchema`](../str/SqliteSchema.md) | SQLite 3 catalog (`sqlite_schema` / `sqlite_master`) loader and schema metadata structures for tables, indexes, views, triggers, and constraints. | [lib/sqlite/sqlite\_schema.sml](../../../../lib/sqlite/sqlite_schema.sml) |

SQLite 3 catalog (`sqlite_schema` / `sqlite_master`) loader and schema
metadata structures for tables, indexes, views, triggers, and constraints.

## Interface

<pre>
signature SQLITE_SCHEMA =
sig
  datatype <a href="#type-generated_kind">generated_kind</a> =
      <a href="#con-genvirtual">GenVirtual</a>
    | <a href="#con-genstored">GenStored</a>
  type <a href="#type-column_info">column_info</a> =
    {<a href="#fld-column_info.name">name</a> : string,
     <a href="#fld-column_info.typename">typeName</a> : string,
     <a href="#fld-column_info.affinity">affinity</a> : SqliteValue.affinity,
     <a href="#fld-column_info.notnull">notNull</a> : bool,
     <a href="#fld-column_info.defaultexpr">defaultExpr</a> : SqliteSql.expr option,
     <a href="#fld-column_info.primarykeyorder">primaryKeyOrder</a> : int,
     <a href="#fld-column_info.collation">collation</a> : string,
     <a href="#fld-column_info.generated">generated</a> : (SqliteSql.expr * generated_kind) option,
     <a href="#fld-column_info.hidden">hidden</a> : bool}
  type <a href="#type-foreign_key_info">foreign_key_info</a> =
    {<a href="#fld-foreign_key_info.id">id</a> : int,
     <a href="#fld-foreign_key_info.table">table</a> : string,
     <a href="#fld-foreign_key_info.fromcols">fromCols</a> : string list,
     <a href="#fld-foreign_key_info.tocols">toCols</a> : string list,
     <a href="#fld-foreign_key_info.ondelete">onDelete</a> : SqliteSql.fk_action,
     <a href="#fld-foreign_key_info.onupdate">onUpdate</a> : SqliteSql.fk_action,
     <a href="#fld-foreign_key_info.deferrable">deferrable</a> : bool,
     <a href="#fld-foreign_key_info.initiallydeferred">initiallyDeferred</a> : bool}
  type <a href="#type-index_col_info">index_col_info</a> =
    {<a href="#fld-index_col_info.colidx">colIdx</a> : int option,
     <a href="#fld-index_col_info.expr">expr</a> : SqliteSql.expr option,
     <a href="#fld-index_col_info.collation">collation</a> : string,
     <a href="#fld-index_col_info.order">order</a> : SqliteSql.sort_order}
  type <a href="#type-index_info">index_info</a> =
    {<a href="#fld-index_info.name">name</a> : string,
     <a href="#fld-index_info.tablename">tableName</a> : string,
     <a href="#fld-index_info.rootpage">rootPage</a> : SqlitePager.page_no,
     <a href="#fld-index_info.unique">unique</a> : bool,
     <a href="#fld-index_info.isprimarykey">isPrimaryKey</a> : bool,
     <a href="#fld-index_info.partialwhere">partialWhere</a> : SqliteSql.expr option,
     <a href="#fld-index_info.cols">cols</a> : index_col_info list,
     <a href="#fld-index_info.sql">sql</a> : string option}
  type <a href="#type-table_info">table_info</a> =
    {<a href="#fld-table_info.name">name</a> : string,
     <a href="#fld-table_info.rootpage">rootPage</a> : SqlitePager.page_no,
     <a href="#fld-table_info.columns">columns</a> : column_info list,
     <a href="#fld-table_info.integerpkcol">integerPkCol</a> : int option,
     <a href="#fld-table_info.autoincrement">autoIncrement</a> : bool,
     <a href="#fld-table_info.withoutrowid">withoutRowid</a> : bool,
     <a href="#fld-table_info.strict">strict</a> : bool,
     <a href="#fld-table_info.checkexprs">checkExprs</a> : SqliteSql.expr list,
     <a href="#fld-table_info.foreignkeys">foreignKeys</a> : foreign_key_info list,
     <a href="#fld-table_info.indexes">indexes</a> : index_info list,
     <a href="#fld-table_info.virtualmodule">virtualModule</a> : (string * string list) option,
     <a href="#fld-table_info.sql">sql</a> : string}
  type <a href="#type-view_info">view_info</a> =
    {<a href="#fld-view_info.name">name</a> : string,
     <a href="#fld-view_info.colnames">colNames</a> : string list option,
     <a href="#fld-view_info.query">query</a> : SqliteSql.select_stmt,
     <a href="#fld-view_info.sql">sql</a> : string}
  type <a href="#type-trigger_info">trigger_info</a> =
    {<a href="#fld-trigger_info.name">name</a> : string,
     <a href="#fld-trigger_info.tablename">tableName</a> : string,
     <a href="#fld-trigger_info.timing">timing</a> : SqliteSql.trigger_timing,
     <a href="#fld-trigger_info.event">event</a> : SqliteSql.trigger_event,
     <a href="#fld-trigger_info.whenexpr">whenExpr</a> : SqliteSql.expr option,
     <a href="#fld-trigger_info.body">body</a> : SqliteSql.stmt list,
     <a href="#fld-trigger_info.sql">sql</a> : string}
  type <a href="#type-catalog">catalog</a>
  val <a href="#val-load">load</a> : SqliteBtree.btree -&gt; catalog
  val <a href="#val-tables">tables</a> : catalog -&gt; table_info list
  val <a href="#val-findtable">findTable</a> : catalog * string -&gt; table_info option
  val <a href="#val-findindex">findIndex</a> : catalog * string -&gt; index_info option
  val <a href="#val-findview">findView</a> : catalog * string -&gt; view_info option
  val <a href="#val-triggersfor">triggersFor</a> : catalog * string -&gt; trigger_info list
  val <a href="#val-schemacookie">schemaCookie</a> : catalog -&gt; Word32.word
end
</pre>

### <a name="type-generated_kind"></a>`generated_kind`

```sml
datatype generated_kind =
    GenVirtual
  | GenStored
```

Whether a generated column is computed on read (`VIRTUAL`) or materialized (`STORED`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-genvirtual"></a>`GenVirtual` |  |  |
| <a name="con-genstored"></a>`GenStored` |  |  |

### <a name="type-column_info"></a>`column_info`

```sml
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
```

Resolved metadata for a single table column.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-column_info.name"></a>`name` | `string` |  |
| <a name="fld-column_info.typename"></a>`typeName` | `string` |  |
| <a name="fld-column_info.affinity"></a>`affinity` | `SqliteValue.affinity` |  |
| <a name="fld-column_info.notnull"></a>`notNull` | `bool` |  |
| <a name="fld-column_info.defaultexpr"></a>`defaultExpr` | `SqliteSql.expr option` |  |
| <a name="fld-column_info.primarykeyorder"></a>`primaryKeyOrder` | `int` |  |
| <a name="fld-column_info.collation"></a>`collation` | `string` |  |
| <a name="fld-column_info.generated"></a>`generated` | `(SqliteSql.expr * generated_kind) option` |  |
| <a name="fld-column_info.hidden"></a>`hidden` | `bool` |  |

### <a name="type-foreign_key_info"></a>`foreign_key_info`

```sml
type foreign_key_info =
  {id : int,
   table : string,
   fromCols : string list,
   toCols : string list,
   onDelete : SqliteSql.fk_action,
   onUpdate : SqliteSql.fk_action,
   deferrable : bool,
   initiallyDeferred : bool}
```

Resolved foreign-key constraint metadata.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-foreign_key_info.id"></a>`id` | `int` |  |
| <a name="fld-foreign_key_info.table"></a>`table` | `string` |  |
| <a name="fld-foreign_key_info.fromcols"></a>`fromCols` | `string list` |  |
| <a name="fld-foreign_key_info.tocols"></a>`toCols` | `string list` |  |
| <a name="fld-foreign_key_info.ondelete"></a>`onDelete` | `SqliteSql.fk_action` |  |
| <a name="fld-foreign_key_info.onupdate"></a>`onUpdate` | `SqliteSql.fk_action` |  |
| <a name="fld-foreign_key_info.deferrable"></a>`deferrable` | `bool` |  |
| <a name="fld-foreign_key_info.initiallydeferred"></a>`initiallyDeferred` | `bool` |  |

### <a name="type-index_col_info"></a>`index_col_info`

```sml
type index_col_info =
  {colIdx : int option,
   expr : SqliteSql.expr option,
   collation : string,
   order : SqliteSql.sort_order}
```

Resolved indexed key column or expression.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-index_col_info.colidx"></a>`colIdx` | `int option` |  |
| <a name="fld-index_col_info.expr"></a>`expr` | `SqliteSql.expr option` |  |
| <a name="fld-index_col_info.collation"></a>`collation` | `string` |  |
| <a name="fld-index_col_info.order"></a>`order` | `SqliteSql.sort_order` |  |

### <a name="type-index_info"></a>`index_info`

```sml
type index_info =
  {name : string,
   tableName : string,
   rootPage : SqlitePager.page_no,
   unique : bool,
   isPrimaryKey : bool,
   partialWhere : SqliteSql.expr option,
   cols : index_col_info list,
   sql : string option}
```

Resolved metadata for an explicit or automatic index.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-index_info.name"></a>`name` | `string` |  |
| <a name="fld-index_info.tablename"></a>`tableName` | `string` |  |
| <a name="fld-index_info.rootpage"></a>`rootPage` | `SqlitePager.page_no` |  |
| <a name="fld-index_info.unique"></a>`unique` | `bool` |  |
| <a name="fld-index_info.isprimarykey"></a>`isPrimaryKey` | `bool` |  |
| <a name="fld-index_info.partialwhere"></a>`partialWhere` | `SqliteSql.expr option` |  |
| <a name="fld-index_info.cols"></a>`cols` | `index_col_info list` |  |
| <a name="fld-index_info.sql"></a>`sql` | `string option` |  |

### <a name="type-table_info"></a>`table_info`

```sml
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
```

Resolved metadata for a base or virtual table.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-table_info.name"></a>`name` | `string` |  |
| <a name="fld-table_info.rootpage"></a>`rootPage` | `SqlitePager.page_no` |  |
| <a name="fld-table_info.columns"></a>`columns` | `column_info list` |  |
| <a name="fld-table_info.integerpkcol"></a>`integerPkCol` | `int option` |  |
| <a name="fld-table_info.autoincrement"></a>`autoIncrement` | `bool` |  |
| <a name="fld-table_info.withoutrowid"></a>`withoutRowid` | `bool` |  |
| <a name="fld-table_info.strict"></a>`strict` | `bool` |  |
| <a name="fld-table_info.checkexprs"></a>`checkExprs` | `SqliteSql.expr list` |  |
| <a name="fld-table_info.foreignkeys"></a>`foreignKeys` | `foreign_key_info list` |  |
| <a name="fld-table_info.indexes"></a>`indexes` | `index_info list` |  |
| <a name="fld-table_info.virtualmodule"></a>`virtualModule` | `(string * string list) option` |  |
| <a name="fld-table_info.sql"></a>`sql` | `string` |  |

### <a name="type-view_info"></a>`view_info`

```sml
type view_info =
  {name : string,
   colNames : string list option,
   query : SqliteSql.select_stmt,
   sql : string}
```

Resolved metadata for a SQL view.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-view_info.name"></a>`name` | `string` |  |
| <a name="fld-view_info.colnames"></a>`colNames` | `string list option` |  |
| <a name="fld-view_info.query"></a>`query` | `SqliteSql.select_stmt` |  |
| <a name="fld-view_info.sql"></a>`sql` | `string` |  |

### <a name="type-trigger_info"></a>`trigger_info`

```sml
type trigger_info =
  {name : string,
   tableName : string,
   timing : SqliteSql.trigger_timing,
   event : SqliteSql.trigger_event,
   whenExpr : SqliteSql.expr option,
   body : SqliteSql.stmt list,
   sql : string}
```

Resolved metadata for a SQL trigger.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-trigger_info.name"></a>`name` | `string` |  |
| <a name="fld-trigger_info.tablename"></a>`tableName` | `string` |  |
| <a name="fld-trigger_info.timing"></a>`timing` | `SqliteSql.trigger_timing` |  |
| <a name="fld-trigger_info.event"></a>`event` | `SqliteSql.trigger_event` |  |
| <a name="fld-trigger_info.whenexpr"></a>`whenExpr` | `SqliteSql.expr option` |  |
| <a name="fld-trigger_info.body"></a>`body` | `SqliteSql.stmt list` |  |
| <a name="fld-trigger_info.sql"></a>`sql` | `string` |  |

### <a name="type-catalog"></a>`catalog`

```sml
type catalog
```

Loaded immutable schema catalog for an attached database.

### <a name="val-load"></a>`load`

```sml
val load : SqliteBtree.btree -> catalog
```

`load tree` reads `sqlite_schema` on Page 1 of `tree` and resolves all
tables, indexes, views, and triggers.

### <a name="val-tables"></a>`tables`

```sml
val tables : catalog -> table_info list
```

`tables cat` lists all tables in `cat` in deterministic name order.

### <a name="val-findtable"></a>`findTable`

```sml
val findTable : catalog * string -> table_info option
```

`findTable (cat, name)` looks up a table case-insensitively by ASCII name.

### <a name="val-findindex"></a>`findIndex`

```sml
val findIndex : catalog * string -> index_info option
```

`findIndex (cat, name)` looks up an index case-insensitively by ASCII name.

### <a name="val-findview"></a>`findView`

```sml
val findView : catalog * string -> view_info option
```

`findView (cat, name)` looks up a view case-insensitively by ASCII name.

### <a name="val-triggersfor"></a>`triggersFor`

```sml
val triggersFor : catalog * string -> trigger_info list
```

`triggersFor (cat, tableName)` returns all triggers attached to `tableName`.

### <a name="val-schemacookie"></a>`schemaCookie`

```sml
val schemaCookie : catalog -> Word32.word
```

`schemaCookie cat` is the database `schema_cookie` from which `cat` was loaded.

---

<sub>Generated by runedoc from lib/sqlite/sqlite\_schema\_sig.sml; do not edit.</sub>
