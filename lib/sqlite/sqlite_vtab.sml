(* file: lib/sqlite/sqlite_vtab.sml *)
(* Virtual Table (`VTAB`) protocol and internal per-connection module registry.

   Implements: SQLITE_VTAB *)
structure SqliteVtab :> SQLITE_VTAB =
struct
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

  type index_constraint =
    {col : int,
     cOp : constraint_op,
     usable : bool}

  type order_by_term =
    {col : int,
     desc : bool}

  type index_info =
    {constraints : index_constraint list,
     orderBy : order_by_term list,
     colUsed : Word64.word}

  type constraint_usage =
    {argvIndex : int option,
     omit : bool}

  type index_plan =
    {usage : constraint_usage list,
     idxNum : int,
     idxStr : string,
     orderByConsumed : bool,
     estimatedCost : real,
     estimatedRows : Int64.int,
     unique : bool}

  datatype update_op =
      VtabDelete of Int64.int
    | VtabInsert of {rowid : Int64.int option, values : SqliteValue.value list}
    | VtabUpdate of {oldRowid : Int64.int, newRowid : Int64.int, values : SqliteValue.value list}

  type cursor =
    {filter : int * string * SqliteValue.value list -> unit,
     next : unit -> unit,
     eof : unit -> bool,
     column : int -> SqliteValue.value,
     rowid : unit -> Int64.int,
     close : unit -> unit}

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

  type exec_sql = string * SqliteValue.value list -> SqliteValue.value list list

  type module_impl =
    {create : (exec_sql * string * string * string list -> vtab) option,
     connect : exec_sql * string * string * string list -> vtab}

  fun readOnlyModule (connect : exec_sql * string * string * string list -> vtab) : module_impl =
    {create = NONE, connect = connect}
end

(* Internal per-connection virtual table module registry (unexported from
   `lib/sqlite/library.build`). *)
structure SqliteVtabRegistry =
struct
  type registry = (string * SqliteVtab.module_impl) StringMap.map ref

  fun create () : registry = ref StringMap.empty

  fun register (reg : registry, name : string, impl : SqliteVtab.module_impl) : unit =
    let
      val key = Ascii.toLower name
    in
      reg := StringMap.insert (!reg, key, (name, impl))
    end

  fun unregister (reg : registry, name : string) : unit =
    let
      val key = Ascii.toLower name
    in
      reg := StringMap.remove (!reg, key)
    end

  fun find (reg : registry, name : string) : SqliteVtab.module_impl option =
    let
      val key = Ascii.toLower name
    in
      case StringMap.find (!reg, key) of
        NONE => NONE
      | SOME (_, impl) => SOME impl
    end

  fun list (reg : registry) : (string * SqliteVtab.module_impl) list =
    StringMap.listItems (!reg)

  fun copy (reg : registry) : registry = ref (!reg)
end
