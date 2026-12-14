# signature SQLITE

[SQLite 3 database engine](../README.md) &rsaquo; Databases &rsaquo; **SQLITE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 76 of 76 entries documented |
| Tests | not listed |
| Source | [lib/sqlite/sqlite\_sig.sml](../../../../lib/sqlite/sqlite_sig.sml) |

## Synopsis

```sml
signature SQLITE
structure Sqlite :> SQLITE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Sqlite`](../str/Sqlite.md) | Idiomatic Standard ML '97 SQLite 3 database engine API: connections, prepared statements, typed row decoders, exception-safe transactions and savepoints, UDFs, collations, virtual tables, authorizer, hooks, and backup. | [lib/sqlite/sqlite.sml](../../../../lib/sqlite/sqlite.sml) |

Idiomatic Standard ML '97 SQLite 3 database engine API: connections,
prepared statements, typed row decoders, exception-safe transactions and
savepoints, UDFs, collations, virtual tables, authorizer, hooks, and backup.

## Interface

<pre>
signature SQLITE =
sig
  datatype <a href="#type-error_code">error_code</a> =
      <a href="#con-errerror">ErrError</a>
    | <a href="#con-errinternal">ErrInternal</a>
    | <a href="#con-errperm">ErrPerm</a>
    | <a href="#con-errabort">ErrAbort</a>
    | <a href="#con-errbusy">ErrBusy</a>
    | <a href="#con-errlocked">ErrLocked</a>
    | <a href="#con-errnomem">ErrNoMem</a>
    | <a href="#con-errreadonly">ErrReadOnly</a>
    | <a href="#con-errinterrupt">ErrInterrupt</a>
    | <a href="#con-errioerr">ErrIoErr</a>
    | <a href="#con-errcorrupt">ErrCorrupt</a>
    | <a href="#con-errnotfound">ErrNotFound</a>
    | <a href="#con-errfull">ErrFull</a>
    | <a href="#con-errcantopen">ErrCantOpen</a>
    | <a href="#con-errprotocol">ErrProtocol</a>
    | <a href="#con-errschema">ErrSchema</a>
    | <a href="#con-errtoobig">ErrTooBig</a>
    | <a href="#con-errconstraint">ErrConstraint</a>
    | <a href="#con-errmismatch">ErrMismatch</a>
    | <a href="#con-errmisuse">ErrMisuse</a>
    | <a href="#con-errrange">ErrRange</a>
    | <a href="#con-errnotadb">ErrNotADb</a>
    | <a href="#con-errauth">ErrAuth</a>
    | <a href="#con-errformat">ErrFormat</a>
  type <a href="#type-error_info">error_info</a> =
    {<a href="#fld-error_info.code">code</a> : error_code,
     <a href="#fld-error_info.extendedcode">extendedCode</a> : int,
     <a href="#fld-error_info.message">message</a> : string,
     <a href="#fld-error_info.sql">sql</a> : string option,
     <a href="#fld-error_info.offset">offset</a> : int option}
  exception <a href="#exn-sqliteerror">SqliteError</a> of error_info
  datatype <a href="#type-limit_kind">limit_kind</a> =
      <a href="#con-limitlength">LimitLength</a>
    | <a href="#con-limitsqllength">LimitSqlLength</a>
    | <a href="#con-limitcolumn">LimitColumn</a>
    | <a href="#con-limitexprdepth">LimitExprDepth</a>
    | <a href="#con-limitcompoundselect">LimitCompoundSelect</a>
    | <a href="#con-limitvdbeop">LimitVdbeOp</a>
    | <a href="#con-limitfunctionarg">LimitFunctionArg</a>
    | <a href="#con-limitattached">LimitAttached</a>
    | <a href="#con-limitlikepatternlength">LimitLikePatternLength</a>
    | <a href="#con-limitvariablenumber">LimitVariableNumber</a>
    | <a href="#con-limittriggerdepth">LimitTriggerDepth</a>
  datatype <a href="#type-auth_action">auth_action</a> =
      <a href="#con-authcreatetable">AuthCreateTable</a>
    | <a href="#con-authcreateindex">AuthCreateIndex</a>
    | <a href="#con-authcreateview">AuthCreateView</a>
    | <a href="#con-authcreatetrigger">AuthCreateTrigger</a>
    | <a href="#con-authdroptable">AuthDropTable</a>
    | <a href="#con-authdropindex">AuthDropIndex</a>
    | <a href="#con-authdropview">AuthDropView</a>
    | <a href="#con-authdroptrigger">AuthDropTrigger</a>
    | <a href="#con-authinsert">AuthInsert</a>
    | <a href="#con-authupdate">AuthUpdate</a>
    | <a href="#con-authdelete">AuthDelete</a>
    | <a href="#con-authselect">AuthSelect</a>
    | <a href="#con-authread">AuthRead</a>
    | <a href="#con-authpragma">AuthPragma</a>
    | <a href="#con-authtransaction">AuthTransaction</a>
    | <a href="#con-authattach">AuthAttach</a>
    | <a href="#con-authdetach">AuthDetach</a>
    | <a href="#con-authaltertable">AuthAlterTable</a>
    | <a href="#con-authreindex">AuthReindex</a>
    | <a href="#con-authanalyze">AuthAnalyze</a>
    | <a href="#con-authfunction">AuthFunction</a>
    | <a href="#con-authsavepoint">AuthSavepoint</a>
    | <a href="#con-authrecursive">AuthRecursive</a>
  datatype <a href="#type-auth_result">auth_result</a> =
      <a href="#con-authok">AuthOk</a>
    | <a href="#con-authdeny">AuthDeny</a>
    | <a href="#con-authignore">AuthIgnore</a>
  datatype <a href="#type-update_kind">update_kind</a> =
      <a href="#con-updateinsert">UpdateInsert</a>
    | <a href="#con-updateupdate">UpdateUpdate</a>
    | <a href="#con-updatedelete">UpdateDelete</a>
  type <a href="#type-open_options">open_options</a> =
    {<a href="#fld-open_options.vfs">vfs</a> : SqliteVfs.vfs option,
     <a href="#fld-open_options.readonly">readOnly</a> : bool,
     <a href="#fld-open_options.create">create</a> : bool,
     <a href="#fld-open_options.uri">uri</a> : bool,
     <a href="#fld-open_options.cachepages">cachePages</a> : int option,
     <a href="#fld-open_options.busytimeoutms">busyTimeoutMs</a> : int option}
  type <a href="#type-db">db</a>
  type <a href="#type-stmt">stmt</a>
  type <a href="#type-row">row</a>
  val <a href="#val-defaultopenoptions">defaultOpenOptions</a> : open_options
  val <a href="#val-version">version</a> : string
  val <a href="#val-opendb">openDb</a> : string -&gt; db
  val <a href="#val-openwith">openWith</a> : string * open_options -&gt; db
  val <a href="#val-openmemory">openMemory</a> : unit -&gt; db
  val <a href="#val-close">close</a> : db -&gt; unit
  val <a href="#val-withdb">withDb</a> : string -&gt; (db -&gt; 'a) -&gt; 'a
  val <a href="#val-withmemory">withMemory</a> : (db -&gt; 'a) -&gt; 'a
  val <a href="#val-exec">exec</a> : db * string -&gt; unit
  val <a href="#val-prepare">prepare</a> : db * string -&gt; stmt
  val <a href="#val-withstmt">withStmt</a> : db * string -&gt; (stmt -&gt; 'a) -&gt; 'a
  val <a href="#val-finalize">finalize</a> : stmt -&gt; unit
  val <a href="#val-reset">reset</a> : stmt -&gt; unit
  val <a href="#val-clearbindings">clearBindings</a> : stmt -&gt; unit
  val <a href="#val-bind">bind</a> : stmt * int * SqliteValue.value -&gt; unit
  val <a href="#val-bindall">bindAll</a> : stmt * SqliteValue.value list -&gt; unit
  val <a href="#val-bindnamed">bindNamed</a> : stmt * string * SqliteValue.value -&gt; unit
  val <a href="#val-bindint">bindInt</a> : stmt * int * int -&gt; unit
  val <a href="#val-bindint64">bindInt64</a> : stmt * int * Int64.int -&gt; unit
  val <a href="#val-bindreal">bindReal</a> : stmt * int * real -&gt; unit
  val <a href="#val-bindtext">bindText</a> : stmt * int * string -&gt; unit
  val <a href="#val-bindblob">bindBlob</a> : stmt * int * Word8Vector.vector -&gt; unit
  val <a href="#val-bindnull">bindNull</a> : stmt * int -&gt; unit
  val <a href="#val-step">step</a> : stmt -&gt; row option
  val <a href="#val-stepall">stepAll</a> : stmt -&gt; row list
  val <a href="#val-fold">fold</a> : (row * 'a -&gt; 'a) -&gt; 'a -&gt; stmt -&gt; 'a
  val <a href="#val-query">query</a> : db * string * SqliteValue.value list -&gt; row list
  val <a href="#val-queryone">queryOne</a> : db * string * SqliteValue.value list -&gt; row option
  val <a href="#val-execparams">execParams</a> : db * string * SqliteValue.value list -&gt; unit
  val <a href="#val-columncount">columnCount</a> : stmt -&gt; int
  val <a href="#val-columnname">columnName</a> : stmt * int -&gt; string
  val <a href="#val-columnvalues">columnValues</a> : row -&gt; SqliteValue.value list
  val <a href="#val-colvalue">colValue</a> : row * int -&gt; SqliteValue.value
  val <a href="#val-colint">colInt</a> : row * int -&gt; int
  val <a href="#val-colint64">colInt64</a> : row * int -&gt; Int64.int
  val <a href="#val-colreal">colReal</a> : row * int -&gt; real
  val <a href="#val-coltext">colText</a> : row * int -&gt; string
  val <a href="#val-colblob">colBlob</a> : row * int -&gt; Word8Vector.vector
  val <a href="#val-colopt">colOpt</a> : (row * int -&gt; 'a) -&gt; row * int -&gt; 'a option
  val <a href="#val-colbyname">colByName</a> : row * string -&gt; SqliteValue.value
  val <a href="#val-withtransaction">withTransaction</a> : db -&gt; SqliteSql.tx_kind -&gt; (db -&gt; 'a) -&gt; 'a
  val <a href="#val-withsavepoint">withSavepoint</a> : db -&gt; string -&gt; (db -&gt; 'a) -&gt; 'a
  val <a href="#val-intransaction">inTransaction</a> : db -&gt; bool
  val <a href="#val-changes">changes</a> : db -&gt; Int64.int
  val <a href="#val-totalchanges">totalChanges</a> : db -&gt; Int64.int
  val <a href="#val-lastinsertrowid">lastInsertRowid</a> : db -&gt; Int64.int
  val <a href="#val-createscalarfn">createScalarFn</a> :
    db * {<a href="#fld-createscalarfn.name">name</a> : string, <a href="#fld-createscalarfn.arity">arity</a> : int option, <a href="#fld-createscalarfn.deterministic">deterministic</a> : bool}
    * (SqliteValue.value list -&gt; SqliteValue.value) -&gt; unit
  val <a href="#val-createaggregatefn">createAggregateFn</a> :
    db * {<a href="#fld-createaggregatefn.name">name</a> : string, <a href="#fld-createaggregatefn.arity">arity</a> : int option, <a href="#fld-createaggregatefn.deterministic">deterministic</a> : bool}
    * (unit -&gt; {step : SqliteValue.value list -&gt; unit,
                final : unit -&gt; SqliteValue.value}) -&gt; unit
  val <a href="#val-createwindowfn">createWindowFn</a> :
    db * {<a href="#fld-createwindowfn.name">name</a> : string, <a href="#fld-createwindowfn.arity">arity</a> : int option, <a href="#fld-createwindowfn.deterministic">deterministic</a> : bool}
    * (unit -&gt; {step : SqliteValue.value list -&gt; unit,
                inverse : SqliteValue.value list -&gt; unit,
                value : unit -&gt; SqliteValue.value,
                final : unit -&gt; SqliteValue.value}) -&gt; unit
  val <a href="#val-createcollation">createCollation</a> : db * string * SqliteValue.collation -&gt; unit
  val <a href="#val-registermodule">registerModule</a> : db * string * SqliteVtab.module_impl -&gt; unit
  val <a href="#val-registerfts5tokenizer">registerFts5Tokenizer</a> : db * SqliteFts5.tokenizer -&gt; unit
  val <a href="#val-registerrtreegeom">registerRtreeGeom</a> : db * string * SqliteRtree.geom_callback -&gt; unit
  val <a href="#val-setbusytimeout">setBusyTimeout</a> : db * int -&gt; unit
  val <a href="#val-setbusyhandler">setBusyHandler</a> : db * (int -&gt; bool) option -&gt; unit
  val <a href="#val-setprogresshandler">setProgressHandler</a> : db * int * (unit -&gt; bool) option -&gt; unit
  val <a href="#val-interrupt">interrupt</a> : db -&gt; unit
  val <a href="#val-setauthorizer">setAuthorizer</a> :
    db * ({<a href="#fld-setauthorizer.action">action</a> : auth_action, <a href="#fld-setauthorizer.arg1">arg1</a> : string option, <a href="#fld-setauthorizer.arg2">arg2</a> : string option,
           <a href="#fld-setauthorizer.dbname">dbName</a> : string option, <a href="#fld-setauthorizer.triggerorview">triggerOrView</a> : string option} -&gt; auth_result) option
    -&gt; unit
  val <a href="#val-settracehook">setTraceHook</a> : db * (string -&gt; unit) option -&gt; unit
  val <a href="#val-setupdatehook">setUpdateHook</a> :
    db * ({<a href="#fld-setupdatehook.kind">kind</a> : update_kind, <a href="#fld-setupdatehook.dbname">dbName</a> : string, <a href="#fld-setupdatehook.tablename">tableName</a> : string, <a href="#fld-setupdatehook.rowid">rowid</a> : Int64.int} -&gt; unit) option
    -&gt; unit
  val <a href="#val-setlimit">setLimit</a> : db * limit_kind * int -&gt; int
  val <a href="#val-getlimit">getLimit</a> : db * limit_kind -&gt; int
  val <a href="#val-schema">schema</a> : db -&gt; SqliteSchema.catalog
  val <a href="#val-explainqueryplan">explainQueryPlan</a> : db * string -&gt; SqlitePlan.eqp_row list
  val <a href="#val-backupto">backupTo</a> : {<a href="#fld-backupto.src">src</a> : db, <a href="#fld-backupto.dest">dest</a> : db, <a href="#fld-backupto.pagesperstep">pagesPerStep</a> : int} -&gt; unit
end
</pre>

### <a name="type-error_code"></a>`error_code`

```sml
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
```

Primary SQLite 3 error codes.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-errerror"></a>`ErrError` |  |  |
| <a name="con-errinternal"></a>`ErrInternal` |  |  |
| <a name="con-errperm"></a>`ErrPerm` |  |  |
| <a name="con-errabort"></a>`ErrAbort` |  |  |
| <a name="con-errbusy"></a>`ErrBusy` |  |  |
| <a name="con-errlocked"></a>`ErrLocked` |  |  |
| <a name="con-errnomem"></a>`ErrNoMem` |  |  |
| <a name="con-errreadonly"></a>`ErrReadOnly` |  |  |
| <a name="con-errinterrupt"></a>`ErrInterrupt` |  |  |
| <a name="con-errioerr"></a>`ErrIoErr` |  |  |
| <a name="con-errcorrupt"></a>`ErrCorrupt` |  |  |
| <a name="con-errnotfound"></a>`ErrNotFound` |  |  |
| <a name="con-errfull"></a>`ErrFull` |  |  |
| <a name="con-errcantopen"></a>`ErrCantOpen` |  |  |
| <a name="con-errprotocol"></a>`ErrProtocol` |  |  |
| <a name="con-errschema"></a>`ErrSchema` |  |  |
| <a name="con-errtoobig"></a>`ErrTooBig` |  |  |
| <a name="con-errconstraint"></a>`ErrConstraint` |  |  |
| <a name="con-errmismatch"></a>`ErrMismatch` |  |  |
| <a name="con-errmisuse"></a>`ErrMisuse` |  |  |
| <a name="con-errrange"></a>`ErrRange` |  |  |
| <a name="con-errnotadb"></a>`ErrNotADb` |  |  |
| <a name="con-errauth"></a>`ErrAuth` |  |  |
| <a name="con-errformat"></a>`ErrFormat` |  |  |

### <a name="type-error_info"></a>`error_info`

```sml
type error_info =
  {code : error_code,
   extendedCode : int,
   message : string,
   sql : string option,
   offset : int option}
```

Structured diagnostic payload carried by [`SqliteError`](#exn-sqliteerror).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-error_info.code"></a>`code` | `error_code` |  |
| <a name="fld-error_info.extendedcode"></a>`extendedCode` | `int` |  |
| <a name="fld-error_info.message"></a>`message` | `string` |  |
| <a name="fld-error_info.sql"></a>`sql` | `string option` |  |
| <a name="fld-error_info.offset"></a>`offset` | `int option` |  |

### <a name="exn-sqliteerror"></a>`SqliteError`

```sml
exception SqliteError of error_info
```

Raised on SQL, constraint, locking, I/O, or misuse errors.

### <a name="type-limit_kind"></a>`limit_kind`

```sml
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
```

Per-connection DoS and complexity resource limits (`sqlite3_limit`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-limitlength"></a>`LimitLength` |  |  |
| <a name="con-limitsqllength"></a>`LimitSqlLength` |  |  |
| <a name="con-limitcolumn"></a>`LimitColumn` |  |  |
| <a name="con-limitexprdepth"></a>`LimitExprDepth` |  |  |
| <a name="con-limitcompoundselect"></a>`LimitCompoundSelect` |  |  |
| <a name="con-limitvdbeop"></a>`LimitVdbeOp` |  |  |
| <a name="con-limitfunctionarg"></a>`LimitFunctionArg` |  |  |
| <a name="con-limitattached"></a>`LimitAttached` |  |  |
| <a name="con-limitlikepatternlength"></a>`LimitLikePatternLength` |  |  |
| <a name="con-limitvariablenumber"></a>`LimitVariableNumber` |  |  |
| <a name="con-limittriggerdepth"></a>`LimitTriggerDepth` |  |  |

### <a name="type-auth_action"></a>`auth_action`

```sml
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
```

Action tags delivered to a connection authorizer callback.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-authcreatetable"></a>`AuthCreateTable` |  |  |
| <a name="con-authcreateindex"></a>`AuthCreateIndex` |  |  |
| <a name="con-authcreateview"></a>`AuthCreateView` |  |  |
| <a name="con-authcreatetrigger"></a>`AuthCreateTrigger` |  |  |
| <a name="con-authdroptable"></a>`AuthDropTable` |  |  |
| <a name="con-authdropindex"></a>`AuthDropIndex` |  |  |
| <a name="con-authdropview"></a>`AuthDropView` |  |  |
| <a name="con-authdroptrigger"></a>`AuthDropTrigger` |  |  |
| <a name="con-authinsert"></a>`AuthInsert` |  |  |
| <a name="con-authupdate"></a>`AuthUpdate` |  |  |
| <a name="con-authdelete"></a>`AuthDelete` |  |  |
| <a name="con-authselect"></a>`AuthSelect` |  |  |
| <a name="con-authread"></a>`AuthRead` |  |  |
| <a name="con-authpragma"></a>`AuthPragma` |  |  |
| <a name="con-authtransaction"></a>`AuthTransaction` |  |  |
| <a name="con-authattach"></a>`AuthAttach` |  |  |
| <a name="con-authdetach"></a>`AuthDetach` |  |  |
| <a name="con-authaltertable"></a>`AuthAlterTable` |  |  |
| <a name="con-authreindex"></a>`AuthReindex` |  |  |
| <a name="con-authanalyze"></a>`AuthAnalyze` |  |  |
| <a name="con-authfunction"></a>`AuthFunction` |  |  |
| <a name="con-authsavepoint"></a>`AuthSavepoint` |  |  |
| <a name="con-authrecursive"></a>`AuthRecursive` |  |  |

### <a name="type-auth_result"></a>`auth_result`

```sml
datatype auth_result =
    AuthOk
  | AuthDeny
  | AuthIgnore
```

Verdict returned by a connection authorizer callback.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-authok"></a>`AuthOk` |  |  |
| <a name="con-authdeny"></a>`AuthDeny` |  |  |
| <a name="con-authignore"></a>`AuthIgnore` |  |  |

### <a name="type-update_kind"></a>`update_kind`

```sml
datatype update_kind =
    UpdateInsert
  | UpdateUpdate
  | UpdateDelete
```

Row-mutation event kind delivered to an update hook.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-updateinsert"></a>`UpdateInsert` |  |  |
| <a name="con-updateupdate"></a>`UpdateUpdate` |  |  |
| <a name="con-updatedelete"></a>`UpdateDelete` |  |  |

### <a name="type-open_options"></a>`open_options`

```sml
type open_options =
  {vfs : SqliteVfs.vfs option,
   readOnly : bool,
   create : bool,
   uri : bool,
   cachePages : int option,
   busyTimeoutMs : int option}
```

Options for [`openWith`](#val-openwith).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-open_options.vfs"></a>`vfs` | `SqliteVfs.vfs option` |  |
| <a name="fld-open_options.readonly"></a>`readOnly` | `bool` |  |
| <a name="fld-open_options.create"></a>`create` | `bool` |  |
| <a name="fld-open_options.uri"></a>`uri` | `bool` |  |
| <a name="fld-open_options.cachepages"></a>`cachePages` | `int option` |  |
| <a name="fld-open_options.busytimeoutms"></a>`busyTimeoutMs` | `int option` |  |

### <a name="type-db"></a>`db`

```sml
type db
```

An open SQLite 3 database connection.

### <a name="type-stmt"></a>`stmt`

```sml
type stmt
```

A prepared SQL statement bound to a connection.

### <a name="type-row"></a>`row`

```sml
type row
```

A single result row yielded by [`step`](#val-step), [`query`](#val-query), or [`fold`](#val-fold).

### <a name="val-defaultopenoptions"></a>`defaultOpenOptions`

```sml
val defaultOpenOptions : open_options
```

Default connection options (read-write, create if missing, `DiskVfs`).

**Example** `#create Sqlite.defaultOpenOptions = true`

### <a name="val-version"></a>`version`

```sml
val version : string
```

Engine compatibility version string (e.g. `"3.45.1-rune"`).

**Example** `String.isPrefix "3.45." Sqlite.version = true`

### <a name="val-opendb"></a>`openDb`

```sml
val openDb : string -> db
```

`openDb path` opens or creates SQLite 3 database `path` with [`defaultOpenOptions`](#val-defaultopenoptions).

### <a name="val-openwith"></a>`openWith`

```sml
val openWith : string * open_options -> db
```

`openWith (path, opts)` opens `path` with explicit VFS, mode, and cache options.

### <a name="val-openmemory"></a>`openMemory`

```sml
val openMemory : unit -> db
```

`openMemory ()` opens a private in-memory database (`:memory:`).

### <a name="val-close"></a>`close`

```sml
val close : db -> unit
```

`close db` finalizes remaining state and closes `db`. Idempotent.

### <a name="val-withdb"></a>`withDb`

```sml
val withDb : string -> (db -> 'a) -> 'a
```

`withDb path f` opens `path`, runs `f db`, and closes [`db`](#type-db) on return or raise.

### <a name="val-withmemory"></a>`withMemory`

```sml
val withMemory : (db -> 'a) -> 'a
```

`withMemory f` opens an in-memory database, runs `f db`, and closes it on exit.

### <a name="val-exec"></a>`exec`

```sml
val exec : db * string -> unit
```

`exec (db, sql)` executes one or more semicolon-separated SQL statements,
discarding result rows.

### <a name="val-prepare"></a>`prepare`

```sml
val prepare : db * string -> stmt
```

`prepare (db, sql)` compiles a single SQL statement into a reusable [`stmt`](#type-stmt).

### <a name="val-withstmt"></a>`withStmt`

```sml
val withStmt : db * string -> (stmt -> 'a) -> 'a
```

`withStmt (db, sql) f` prepares `sql`, runs `f st`, and finalizes `st` on exit.

### <a name="val-finalize"></a>`finalize`

```sml
val finalize : stmt -> unit
```

`finalize st` releases resources owned by prepared statement `st`.

### <a name="val-reset"></a>`reset`

```sml
val reset : stmt -> unit
```

`reset st` resets `st` to its initial state for re-execution, keeping bindings.

### <a name="val-clearbindings"></a>`clearBindings`

```sml
val clearBindings : stmt -> unit
```

`clearBindings st` resets all bound parameters on `st` to [`SqliteValue.Null`](../sig/SQLITE_VALUE.md#con-null).

### <a name="val-bind"></a>`bind`

```sml
val bind : stmt * int * SqliteValue.value -> unit
```

`bind (st, idx, v)` binds value `v` to 1-based parameter `idx`.

### <a name="val-bindall"></a>`bindAll`

```sml
val bindAll : stmt * SqliteValue.value list -> unit
```

`bindAll (st, vals)` binds `vals` sequentially to parameters `1..length vals`.

### <a name="val-bindnamed"></a>`bindNamed`

```sml
val bindNamed : stmt * string * SqliteValue.value -> unit
```

`bindNamed (st, name, v)` binds `v` to named parameter `name` (`:x`, `@x`, `$x`).

### <a name="val-bindint"></a>`bindInt`

```sml
val bindInt : stmt * int * int -> unit
```

`bindInt (st, idx, n)` binds SML `int` `n` as 64-bit SQLite integer at `idx`.

### <a name="val-bindint64"></a>`bindInt64`

```sml
val bindInt64 : stmt * int * Int64.int -> unit
```

`bindInt64 (st, idx, n)` binds [`Int64.int`](../../basis/sig/INTEGER.md#type-int) `n` at 1-based parameter `idx`.

### <a name="val-bindreal"></a>`bindReal`

```sml
val bindReal : stmt * int * real -> unit
```

`bindReal (st, idx, r)` binds [`real`](../../basis/sig/REAL.md#val-fromint) `r` (or `Null` if NaN) at `idx`.

### <a name="val-bindtext"></a>`bindText`

```sml
val bindText : stmt * int * string -> unit
```

`bindText (st, idx, s)` binds UTF-8 string `s` at 1-based parameter `idx`.

### <a name="val-bindblob"></a>`bindBlob`

```sml
val bindBlob : stmt * int * Word8Vector.vector -> unit
```

`bindBlob (st, idx, b)` binds raw bytes `b` at 1-based parameter `idx`.

### <a name="val-bindnull"></a>`bindNull`

```sml
val bindNull : stmt * int -> unit
```

`bindNull (st, idx)` binds `NULL` at 1-based parameter `idx`.

### <a name="val-step"></a>`step`

```sml
val step : stmt -> row option
```

`step st` advances `st` by one result row, returning `SOME row` or `NONE` when done.

### <a name="val-stepall"></a>`stepAll`

```sml
val stepAll : stmt -> row list
```

`stepAll st` steps `st` to completion and returns all remaining rows in order.

### <a name="val-fold"></a>`fold`

```sml
val fold : (row * 'a -> 'a) -> 'a -> stmt -> 'a
```

`fold f init st` streams every row of `st` through `f` in O(1) memory.

### <a name="val-query"></a>`query`

```sml
val query : db * string * SqliteValue.value list -> row list
```

`query (db, sql, params)` prepares, binds `params`, collects all rows, and finalizes.

### <a name="val-queryone"></a>`queryOne`

```sml
val queryOne : db * string * SqliteValue.value list -> row option
```

`queryOne (db, sql, params)` returns the first row of `sql`, or `NONE` if empty.

### <a name="val-execparams"></a>`execParams`

```sml
val execParams : db * string * SqliteValue.value list -> unit
```

`execParams (db, sql, params)` executes a parameterized statement, discarding rows.

### <a name="val-columncount"></a>`columnCount`

```sml
val columnCount : stmt -> int
```

`columnCount st` is the number of result columns of prepared statement `st`.

### <a name="val-columnname"></a>`columnName`

```sml
val columnName : stmt * int -> string
```

`columnName (st, i)` is the name of 0-based result column `i`.

### <a name="val-columnvalues"></a>`columnValues`

```sml
val columnValues : row -> SqliteValue.value list
```

`columnValues r` returns all values of result row `r` as a list.

### <a name="val-colvalue"></a>`colValue`

```sml
val colValue : row * int -> SqliteValue.value
```

`colValue (r, i)` returns the raw dynamic value at 0-based column `i`.

### <a name="val-colint"></a>`colInt`

```sml
val colInt : row * int -> int
```

`colInt (r, i)` decodes 0-based column `i` as an SML `int`. Raises `SqliteError (ErrMismatch, ...)` on `Null` or overflow.

### <a name="val-colint64"></a>`colInt64`

```sml
val colInt64 : row * int -> Int64.int
```

`colInt64 (r, i)` decodes 0-based column `i` as [`Int64.int`](../../basis/sig/INTEGER.md#type-int).

### <a name="val-colreal"></a>`colReal`

```sml
val colReal : row * int -> real
```

`colReal (r, i)` decodes 0-based column `i` as [`real`](../../basis/sig/REAL.md#val-fromint).

### <a name="val-coltext"></a>`colText`

```sml
val colText : row * int -> string
```

`colText (r, i)` decodes 0-based column `i` as UTF-8 `string`.

### <a name="val-colblob"></a>`colBlob`

```sml
val colBlob : row * int -> Word8Vector.vector
```

`colBlob (r, i)` decodes 0-based column `i` as [`Word8Vector.vector`](../../basis/sig/MONO_VECTOR.md#type-vector).

### <a name="val-colopt"></a>`colOpt`

```sml
val colOpt : (row * int -> 'a) -> row * int -> 'a option
```

`colOpt dec (r, i)` returns `NONE` if column `i` is `Null`, else `SOME (dec (r, i))`.

### <a name="val-colbyname"></a>`colByName`

```sml
val colByName : row * string -> SqliteValue.value
```

`colByName (r, name)` looks up a column value in `r` by case-insensitive column name.

### <a name="val-withtransaction"></a>`withTransaction`

```sml
val withTransaction : db -> SqliteSql.tx_kind -> (db -> 'a) -> 'a
```

`withTransaction db kind f` begins a transaction of `kind`, runs `f db`,
commits on normal return, and rolls back before re-raising on exception.

### <a name="val-withsavepoint"></a>`withSavepoint`

```sml
val withSavepoint : db -> string -> (db -> 'a) -> 'a
```

`withSavepoint db name f` opens savepoint `name`, runs `f db`, releases
on normal return, and rolls back to and releases `name` on exception.

### <a name="val-intransaction"></a>`inTransaction`

```sml
val inTransaction : db -> bool
```

`inTransaction db` is `true` iff `db` is currently inside an explicit transaction.

### <a name="val-changes"></a>`changes`

```sml
val changes : db -> Int64.int
```

`changes db` is the number of rows modified by the most recent DML statement.

### <a name="val-totalchanges"></a>`totalChanges`

```sml
val totalChanges : db -> Int64.int
```

`totalChanges db` is the cumulative count of rows modified since `db` opened.

### <a name="val-lastinsertrowid"></a>`lastInsertRowid`

```sml
val lastInsertRowid : db -> Int64.int
```

`lastInsertRowid db` is the 64-bit `rowid` of the most recent successful `INSERT`.

### <a name="val-createscalarfn"></a>`createScalarFn`

```sml
val createScalarFn :
  db * {name : string, arity : int option, deterministic : bool}
  * (SqliteValue.value list -> SqliteValue.value) -> unit
```

`createScalarFn (db, spec, f)` registers a custom SML scalar SQL function.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-createscalarfn.name"></a>`name` | `string` |  |
| <a name="fld-createscalarfn.arity"></a>`arity` | `int option` |  |
| <a name="fld-createscalarfn.deterministic"></a>`deterministic` | `bool` |  |

### <a name="val-createaggregatefn"></a>`createAggregateFn`

```sml
val createAggregateFn :
  db * {name : string, arity : int option, deterministic : bool}
  * (unit -> {step : SqliteValue.value list -> unit,
              final : unit -> SqliteValue.value}) -> unit
```

`createAggregateFn (db, spec, mk)` registers a custom SML aggregate SQL function.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-createaggregatefn.name"></a>`name` | `string` |  |
| <a name="fld-createaggregatefn.arity"></a>`arity` | `int option` |  |
| <a name="fld-createaggregatefn.deterministic"></a>`deterministic` | `bool` |  |

### <a name="val-createwindowfn"></a>`createWindowFn`

```sml
val createWindowFn :
  db * {name : string, arity : int option, deterministic : bool}
  * (unit -> {step : SqliteValue.value list -> unit,
              inverse : SqliteValue.value list -> unit,
              value : unit -> SqliteValue.value,
              final : unit -> SqliteValue.value}) -> unit
```

`createWindowFn (db, spec, mk)` registers a custom SML window SQL function
supporting moving frames via `inverse` and `value`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-createwindowfn.name"></a>`name` | `string` |  |
| <a name="fld-createwindowfn.arity"></a>`arity` | `int option` |  |
| <a name="fld-createwindowfn.deterministic"></a>`deterministic` | `bool` |  |

### <a name="val-createcollation"></a>`createCollation`

```sml
val createCollation : db * string * SqliteValue.collation -> unit
```

`createCollation (db, name, cmp)` registers custom collation `name` on `db`.

### <a name="val-registermodule"></a>`registerModule`

```sml
val registerModule : db * string * SqliteVtab.module_impl -> unit
```

`registerModule (db, name, m)` registers virtual table module `name` on `db`.

### <a name="val-registerfts5tokenizer"></a>`registerFts5Tokenizer`

```sml
val registerFts5Tokenizer : db * SqliteFts5.tokenizer -> unit
```

`registerFts5Tokenizer (db, tok)` registers a custom FTS5 tokenizer on `db`.

### <a name="val-registerrtreegeom"></a>`registerRtreeGeom`

```sml
val registerRtreeGeom : db * string * SqliteRtree.geom_callback -> unit
```

`registerRtreeGeom (db, name, cb)` registers an R\*Tree `MATCH` geometry callback.

### <a name="val-setbusytimeout"></a>`setBusyTimeout`

```sml
val setBusyTimeout : db * int -> unit
```

`setBusyTimeout (db, ms)` configures exponential backoff up to `ms` ms on [`ErrBusy`](#con-errbusy).

### <a name="val-setbusyhandler"></a>`setBusyHandler`

```sml
val setBusyHandler : db * (int -> bool) option -> unit
```

`setBusyHandler (db, h)` installs or clears a custom retry predicate (`attempts -> retry`).

### <a name="val-setprogresshandler"></a>`setProgressHandler`

```sml
val setProgressHandler : db * int * (unit -> bool) option -> unit
```

`setProgressHandler (db, stepInterval, h)` installs or clears a query-cancellation
callback invoked every `stepInterval` execution steps (`true` interrupts).

### <a name="val-interrupt"></a>`interrupt`

```sml
val interrupt : db -> unit
```

`interrupt db` marks any in-progress query on `db` to abort with [`ErrInterrupt`](#con-errinterrupt).

### <a name="val-setauthorizer"></a>`setAuthorizer`

```sml
val setAuthorizer :
  db * ({action : auth_action, arg1 : string option, arg2 : string option,
         dbName : string option, triggerOrView : string option} -> auth_result) option
  -> unit
```

`setAuthorizer (db, f)` installs or clears a compile-time SQL authorizer.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-setauthorizer.action"></a>`action` | `auth_action` |  |
| <a name="fld-setauthorizer.arg1"></a>`arg1` | `string option` |  |
| <a name="fld-setauthorizer.arg2"></a>`arg2` | `string option` |  |
| <a name="fld-setauthorizer.dbname"></a>`dbName` | `string option` |  |
| <a name="fld-setauthorizer.triggerorview"></a>`triggerOrView` | `string option` |  |

### <a name="val-settracehook"></a>`setTraceHook`

```sml
val setTraceHook : db * (string -> unit) option -> unit
```

`setTraceHook (db, f)` installs or clears a SQL execution trace callback.

### <a name="val-setupdatehook"></a>`setUpdateHook`

```sml
val setUpdateHook :
  db * ({kind : update_kind, dbName : string, tableName : string, rowid : Int64.int} -> unit) option
  -> unit
```

`setUpdateHook (db, f)` installs or clears a row-level DML notification hook.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-setupdatehook.kind"></a>`kind` | `update_kind` |  |
| <a name="fld-setupdatehook.dbname"></a>`dbName` | `string` |  |
| <a name="fld-setupdatehook.tablename"></a>`tableName` | `string` |  |
| <a name="fld-setupdatehook.rowid"></a>`rowid` | `Int64.int` |  |

### <a name="val-setlimit"></a>`setLimit`

```sml
val setLimit : db * limit_kind * int -> int
```

`setLimit (db, kind, newVal)` sets limit `kind` (if `newVal >= 0`) and
returns the previous limit value.

### <a name="val-getlimit"></a>`getLimit`

```sml
val getLimit : db * limit_kind -> int
```

`getLimit (db, kind)` returns the current value of resource limit `kind`.

### <a name="val-schema"></a>`schema`

```sml
val schema : db -> SqliteSchema.catalog
```

`schema db` returns the loaded [`SqliteSchema.catalog`](../sig/SQLITE_SCHEMA.md#type-catalog) for `db`'s `main` database.

### <a name="val-explainqueryplan"></a>`explainQueryPlan`

```sml
val explainQueryPlan : db * string -> SqlitePlan.eqp_row list
```

`explainQueryPlan (db, sql)` returns the `EXPLAIN QUERY PLAN` tree for `sql`.

### <a name="val-backupto"></a>`backupTo`

```sml
val backupTo : {src : db, dest : db, pagesPerStep : int} -> unit
```

`backupTo {src, dest, pagesPerStep}` performs an online backup from `src`
to `dest` using [`SqliteBackup`](../str/SqliteBackup.md).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-backupto.src"></a>`src` | `db` |  |
| <a name="fld-backupto.dest"></a>`dest` | `db` |  |
| <a name="fld-backupto.pagesperstep"></a>`pagesPerStep` | `int` |  |

---

<sub>Generated by runedoc from lib/sqlite/sqlite\_sig.sml; do not edit.</sub>
