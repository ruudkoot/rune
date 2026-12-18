(* Demand-loaded `lib/sqlite` backend implementing `RelPlan.backend_source`
   with full SQL query pushdown (`WHERE`, `INNER`/`LEFT JOIN`, `GROUP BY`,
   `HAVING`, `ORDER BY`, `LIMIT`, `DISTINCT`), hybrid SQL+UDF predicate
   splitting, and bidirectional table export/import.

   Area: Databases *)
signature REL_SQLITE =
sig
  (* `backendSource (db, tableName, cols)` builds a pushdown-capable `RelPlan.backend_source` over SQLite table `tableName`. *)
  val backendSource : Sqlite.db * string * RelCol.any_col list -> RelPlan.backend_source

  (* `scanTable (db, tableName, cols)` wraps SQLite table `tableName` as a lazy database-backed `Rel.t` supporting full and hybrid SQL pushdown. *)
  val scanTable : Sqlite.db * string * RelCol.any_col list -> Rel.t

  (* `scanQuery (db, sql, cols)` wraps an arbitrary read-only SQL `SELECT` query as a lazy `Rel.t` (subquery pushdown). *)
  val scanQuery : Sqlite.db * string * RelCol.any_col list -> Rel.t

  (* `fromTable (db, tableName, cols)` eagerly reads all rows of SQLite table `tableName` into an in-memory `Rel.t`. *)
  val fromTable : Sqlite.db * string * RelCol.any_col list -> Rel.t

  (* `fromQuery (db, sql, cols)` eagerly executes `sql` on `db` and materializes the result into `Rel.t`. *)
  val fromQuery : Sqlite.db * string * RelCol.any_col list -> Rel.t

  (* `toTable (db, tableName, r)` creates or replaces SQLite table `tableName` with the schema and rows of `r`. *)
  val toTable : Sqlite.db * string * Rel.t -> unit

  (* `lastSql r` returns the generated SQL text from the last `RelSqlite` materialization of `r` (or `""` if in-memory). *)
  val lastSql : Rel.t -> string
end
