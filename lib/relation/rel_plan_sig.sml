(* Pluggable external database/storage backend protocol, lazy relational-algebra
   query plans, algebraic and physical query optimizer (projection pruning,
   predicate/join pushdown, hybrid SQL/UDF splitting, lattice rollup, and
   automatic cyclic multi-way WCOJ dispatch), and plan explainers.

   Area: Databases *)
signature REL_PLAN =
sig
  (* ---- Types ---- *)

  (* Pushdown capabilities advertised by an external backend (such as `RelSqlite` or a future Postgres/Parquet/`lib/cube` backend). *)
  type backend_caps = {
    pushFilter : bool,       (* Backend can execute pushable `RelExpr` filter predicates. *)
    pushProject : bool,      (* Backend can prune/project columns at scan time. *)
    pushJoin : bool,         (* Backend can push inner/left joins between two sources sharing the same `backendId`. *)
    pushGroupBy : bool,      (* Backend can push `GROUP BY` + SQL aggregates. *)
    pushGroupingSets : bool, (* Backend natively supports `GROUPING SETS`/`ROLLUP`/`CUBE`. *)
    pushSort : bool,         (* Backend can push `ORDER BY`. *)
    pushLimit : bool,        (* Backend can push `LIMIT`/`OFFSET`. *)
    pushDistinct : bool      (* Backend can push `DISTINCT`. *)
  }

  (* Execution telemetry returned by an external backend scan or pushdown query. *)
  type exec_telemetry = {
    rowsFetched : int,        (* Actual rows pulled across the backend cursor boundary. *)
    pushedFilter : bool,      (* `true` if a filter predicate was pushed to the backend. *)
    pushedJoin : bool,        (* `true` if a join was pushed to the backend. *)
    pushedGroupBy : bool,     (* `true` if aggregation was pushed to the backend. *)
    pushedCols : string list, (* Exact column names requested from the backend after pruning. *)
    pushedLimit : int option, (* Row limit pushed to the backend, if any. *)
    backendDetail : string    (* Backend-specific query text (e.g., generated SQL) or scan summary. *)
  }

  (* Join kind for logical plans and backend pushdown negotiation. *)
  datatype join_kind =
      JoinInner     (* Inner equijoin. *)
    | JoinLeft      (* Left outer equijoin. *)
    | JoinRight     (* Right outer equijoin. *)
    | JoinFull      (* Full outer equijoin. *)
    | JoinSemi      (* Left semijoin. *)
    | JoinAnti      (* Left antijoin. *)

  (* Logical pushdown operation offered by `RelPlan.optimize` to an external `backend_source`. *)
  datatype push_op =
      PushFilter of bool RelExpr.t
    | PushProject of string list
    | PushJoin of {kind : join_kind, right : backend_source, on : (string * string) list}
    | PushGroupBy of {by : RelCol.any_col list, aggs : RelExpr.agg list}
    | PushSort of RelExpr.sort_spec list
    | PushLimit of int
    | PushDistinct

  (* Abstract pluggable external data source (`lib/sqlite`, streaming CSV, remote SQL, or future `lib/cube` cuboid). *)
  and backend_source = BackendSource of {
    backendId : string,      (* Connection/instance identity for safe same-backend join pushdown. *)
    schema : (string * RelCol.col_kind) list, (* Output column names and kinds. *)
    caps : backend_caps,     (* Supported pushdown capabilities. *)
    tryPush : push_op -> backend_source option, (* Attempts to fold `push_op` into the backend query. *)
    execute : unit -> RelCol.col_data list * int * exec_telemetry, (* Executes the pushed query and yields columns, row count, and telemetry. *)
    describe : unit -> string (* Human-readable summary for `explain`. *)
  }

  (* Optimizer configuration flags. *)
  type opt_config = {
    pruneProjections : bool,   (* Eliminate dead columns down to scans. *)
    pushPredicates : bool,     (* Push filters below joins/projections and split hybrid SQL/UDF predicates. *)
    fuseFilters : bool,        (* Fuse adjacent filters and projections. *)
    pushToBackends : bool,     (* Negotiate `tryPush` with `ExternalScan` backends. *)
    latticeRollup : bool,      (* Share bottom-up scans across `GroupingSets`/`Rollup`/`Cube` cuboids. *)
    autoCyclicWcoj : bool      (* Rewrite cyclic multi-way equi-join subtrees onto CSR Leapfrog Triejoin (`WcojNode`). *)
  }

  (* Single column assignment item for `withCols`. *)
  type proj_item

  (* Lazy logical or optimized physical query plan. *)
  type plan

  (* ---- Defaults & Plan Construction / Optimization ---- *)

  (* Default optimizer configuration with all passes enabled, including automatic cyclic WCOJ dispatch. *)
  val defaultConfig : opt_config

  (* Empty execution telemetry record (`rowsFetched = 0`). *)
  val emptyTelemetry : exec_telemetry

  (* `colAssign c e` pairs output column witness `c` with typed expression `e` for `withCols`. *)
  val colAssign : 'a RelCol.col -> 'a RelExpr.t -> proj_item

  (* `externalScan src` wraps a pluggable `backend_source` as a lazy plan leaf. *)
  val externalScan : backend_source -> plan

  (* `optimize p` runs `optimizeWith defaultConfig p`. *)
  val optimize : plan -> plan

  (* `optimizeWith cfg p` rewrites logical plan `p` according to `cfg` while preserving exact relational semantics. *)
  val optimizeWith : opt_config -> plan -> plan

  (* `inferSchema p` derives the output `(columnName, colKind option)` list of `p` without executing it. *)
  val inferSchema : plan -> (string * RelCol.col_kind option) list

  (* `usesCyclicWcoj p` is `true` iff `p` contains an automatically dispatched `WcojNode` for a cyclic multi-way join. *)
  val usesCyclicWcoj : plan -> bool

  (* `toString p` renders `p` as a compact indented plan tree string. *)
  val toString : plan -> string

  (* `toDoc p` renders `p` as a `Pretty.doc` tree for logs and REPL inspection. *)
  val toDoc : plan -> unit Pretty.doc
end
