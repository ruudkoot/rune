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
