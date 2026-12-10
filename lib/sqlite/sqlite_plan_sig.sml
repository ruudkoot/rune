(* file: lib/sqlite/sqlite_plan_sig.sml *)
(* Cost-based SQL query planner (`ANALYZE`, `sqlite_stat1`, index and join
   selection, `EXPLAIN QUERY PLAN`) and Volcano resumable pull-cursor executor.

   Area: Databases *)
signature SQLITE_PLAN =
sig
  (* A single row of SQLite `EXPLAIN QUERY PLAN` output. *)
  type eqp_row =
    {id : int,
     parent : int,
     notused : int,
     detail : string}

  (* A single row of native physical-plan `EXPLAIN` output. *)
  type plan_step =
    {addr : int,
     opcode : string,
     p1 : int,
     p2 : int,
     p3 : int,
     p4 : string,
     p5 : int,
     comment : string}

  (* Decoded `sqlite_stat1` selectivity row. *)
  type stat1_entry =
    {table : string,
     index : string option,
     stat : string}

  (* A compiled, immutable physical query plan. *)
  type plan

  (* A stateful, resumable Volcano pull-iterator execution cursor. *)
  type cursor

  (* `explainQueryPlan p` returns the SQLite-compatible `EXPLAIN QUERY PLAN`
     tree for compiled plan `p`. *)
  val explainQueryPlan : plan -> eqp_row list

  (* `explainSteps p` returns the structured native physical-plan steps for `p`. *)
  val explainSteps : plan -> plan_step list

  (* `prettyPlan p` renders the physical operator tree of `p` as a `Pretty.doc`. *)
  val prettyPlan : plan -> unit Pretty.doc

  (* `columnNames p` returns the declared output column names of `p`. *)
  val columnNames : plan -> string list

  (* `paramCount p` returns the highest bind-parameter index in `p`. *)
  val paramCount : plan -> int

  (* `paramIndex (p, name)` returns the 1-based parameter index for named
     parameter `name` (`:x`, `@x`, `$x`), if present. *)
  val paramIndex : plan * string -> int option

  (* `isReadOnly p` is `true` iff executing `p` cannot modify database state. *)
  val isReadOnly : plan -> bool

  (* `step c` pulls the next result row from cursor `c`, or `NONE` when done. *)
  val step : cursor -> SqliteValue.value vector option

  (* `reset c` rewinds cursor `c` so it can be re-executed with new bindings. *)
  val reset : cursor -> unit

  (* `close c` releases all B-tree and virtual-table cursors held by `c`. *)
  val close : cursor -> unit
end
