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
