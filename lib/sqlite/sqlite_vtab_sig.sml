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
