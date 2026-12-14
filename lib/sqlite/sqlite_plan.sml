(* file: lib/sqlite/sqlite_plan.sml *)
(* Cost-based SQL query planner (`ANALYZE`, `sqlite_stat1`, index and join
   selection, `EXPLAIN QUERY PLAN`) and Volcano resumable pull-cursor executor.

   Implements: SQLITE_PLAN *)

(* Unexported internal module opaquely sealing `plan` and `cursor` while
   exposing compilation, cursor opening, parameter binding, EXPLAIN wrapping,
   and ANALYZE helpers to `SqliteDml`, `SqlitePragma`, and `Sqlite`. *)
structure SqlitePlanInternal :>
sig
  type eqp_row =
    {id : int,
     parent : int,
     notused : int,
     detail : string}

  type plan_step =
    {addr : int,
     opcode : string,
     p1 : int,
     p2 : int,
     p3 : int,
     p4 : string,
     p5 : int,
     comment : string}

  type stat1_entry =
    {table : string,
     index : string option,
     stat : string}

  type plan
  type cursor

  exception PlanError of string
  exception ExecInterrupted

  val explainQueryPlan : plan -> eqp_row list
  val explainSteps : plan -> plan_step list
  val prettyPlan : plan -> unit Pretty.doc
  val columnNames : plan -> string list
  val paramCount : plan -> int
  val paramIndex : plan * string -> int option
  val isReadOnly : plan -> bool

  val step : cursor -> SqliteValue.value vector option
  val reset : cursor -> unit
  val close : cursor -> unit

  val compileSelect :
    {ctx : SqlitePlanner.plan_ctx,
     query : SqliteSql.select_stmt} -> plan

  val compileSelectWithAgg :
    {ctx : SqlitePlanner.plan_ctx,
     query : SqliteSql.select_stmt,
     isAggregateFn : (string -> bool) option} -> plan

  val fromCompiled :
    {compiled : SqlitePlanner.compiled_plan,
     readOnly : bool} -> plan

  val fromOp :
    {rootOp : SqlitePlanner.phys_op,
     colNames : string list,
     paramCount : int,
     namedParams : int StringMap.map,
     readOnly : bool} -> plan

  val compiledPlan : plan -> SqlitePlanner.compiled_plan

  val openCursor :
    {plan : plan,
     ctx : SqliteExec.exec_ctx} -> cursor

  val openCursorWithWindow :
    {plan : plan,
     ctx : SqliteExec.exec_ctx,
     mkWindow : (string -> (unit -> SqliteWindow.window_acc) option) option} -> cursor

  val defaultExecCtx :
    {btree : SqliteBtree.btree,
     catalog : SqliteSchemaInternal.catalog,
     bindValues : SqliteValue.value vector,
     namedParams : int StringMap.map} -> SqliteExec.exec_ctx

  val loadStat1 : SqliteBtree.btree * SqliteSchemaInternal.catalog -> stat1_entry list
  val analyze : SqliteBtree.btree * SqliteSchemaInternal.catalog * string option -> stat1_entry list
end =
struct
  type eqp_row = SqlitePlanner.eqp_row
  type plan_step = SqlitePlanner.plan_step
  type stat1_entry = SqlitePlanner.stat1_entry

  type plan = SqlitePlanner.compiled_plan
  type cursor = SqliteExec.cursor_impl

  exception PlanError = SqlitePlanner.PlanError
  exception ExecInterrupted = SqliteExec.ExecInterrupted

  fun explainQueryPlan (p : plan) : eqp_row list = #eqp p
  fun explainSteps (p : plan) : plan_step list = #steps p
  fun prettyPlan (p : plan) : unit Pretty.doc = SqlitePlanner.prettyOp (#rootOp p)
  fun columnNames (p : plan) : string list = #colNames p
  fun paramCount (p : plan) : int = #paramCount p
  fun paramIndex (p : plan, name : string) : int option = StringMap.find (#namedParams p, name)
  fun isReadOnly (p : plan) : bool = #readOnly p

  fun step (c : cursor) : SqliteValue.value vector option = #step c ()
  fun reset (c : cursor) : unit = #reset c ()
  fun close (c : cursor) : unit = #close c ()

  fun compileSelect {ctx : SqlitePlanner.plan_ctx, query : SqliteSql.select_stmt} : plan =
    SqlitePlanner.compileSelect {ctx = ctx, query = query}

  fun compileSelectWithAgg
        {ctx : SqlitePlanner.plan_ctx,
         query : SqliteSql.select_stmt,
         isAggregateFn : (string -> bool) option} : plan =
    SqlitePlanner.compileSelectWithAgg {ctx = ctx, query = query, isAggregateFn = isAggregateFn}

  fun fromCompiled {compiled : SqlitePlanner.compiled_plan, readOnly : bool} : plan =
    {rootOp = #rootOp compiled,
     colNames = #colNames compiled,
     paramCount = #paramCount compiled,
     namedParams = #namedParams compiled,
     readOnly = readOnly,
     eqp = #eqp compiled,
     steps = #steps compiled}

  fun fromOp {rootOp : SqlitePlanner.phys_op,
              colNames : string list,
              paramCount : int,
              namedParams : int StringMap.map,
              readOnly : bool} : plan =
    {rootOp = rootOp,
     colNames = colNames,
     paramCount = paramCount,
     namedParams = namedParams,
     readOnly = readOnly,
     eqp = SqlitePlanner.buildEqp rootOp,
     steps = SqlitePlanner.buildExplainSteps rootOp}

  fun compiledPlan (p : plan) : SqlitePlanner.compiled_plan = p

  fun effExecCtx (plan : plan, ctx : SqliteExec.exec_ctx) : SqliteExec.exec_ctx =
    {btree = #btree ctx,
     btreeLookup = #btreeLookup ctx,
     catalog = #catalog ctx,
     catalogLookup = #catalogLookup ctx,
     vtabLookup = #vtabLookup ctx,
     vtabRegistry = #vtabRegistry ctx,
     bindValues = #bindValues ctx,
     namedParams =
       if StringMap.isEmpty (#namedParams ctx) then #namedParams plan
       else #namedParams ctx,
     exprHooks = #exprHooks ctx,
     mkAggregate = #mkAggregate ctx,
     mkAggregateWithSubtypes = #mkAggregateWithSubtypes ctx,
     progressCheck = #progressCheck ctx,
     caseSensitiveLike = #caseSensitiveLike ctx,
     maxSortRows = #maxSortRows ctx}

  fun openCursor {plan : plan, ctx : SqliteExec.exec_ctx} : cursor =
    SqliteExec.openPlanCursor {ctx = effExecCtx (plan, ctx), plan = plan}

  fun openCursorWithWindow
        {plan : plan,
         ctx : SqliteExec.exec_ctx,
         mkWindow : (string -> (unit -> SqliteWindow.window_acc) option) option} : cursor =
    SqliteExec.openPlanCursorWithWindow
      {ctx = effExecCtx (plan, ctx), plan = plan, mkWindow = mkWindow}

  fun defaultExecCtx {btree : SqliteBtree.btree,
                      catalog : SqliteSchemaInternal.catalog,
                      bindValues : SqliteValue.value vector,
                      namedParams : int StringMap.map} : SqliteExec.exec_ctx =
    {btree = btree,
     btreeLookup = NONE,
     catalog = catalog,
     catalogLookup = NONE,
     vtabLookup = NONE,
     vtabRegistry = NONE,
     bindValues = bindValues,
     namedParams = namedParams,
     exprHooks = SqliteExpr.defaultHooks,
     mkAggregate = NONE,
     mkAggregateWithSubtypes = NONE,
     progressCheck = NONE,
     caseSensitiveLike = false,
     maxSortRows = 65536}

  val loadStat1 = SqlitePlanner.loadStat1
  val analyze = SqlitePlanner.analyzeToStat1
end

(* Cost-based SQL query planner (`ANALYZE`, `sqlite_stat1`, index and join
   selection, `EXPLAIN QUERY PLAN`) and Volcano resumable pull-cursor executor.

   Implements: SQLITE_PLAN *)
structure SqlitePlan : SQLITE_PLAN =
struct
  type eqp_row = SqlitePlanInternal.eqp_row
  type plan_step = SqlitePlanInternal.plan_step
  type stat1_entry = SqlitePlanInternal.stat1_entry
  type plan = SqlitePlanInternal.plan
  type cursor = SqlitePlanInternal.cursor

  val explainQueryPlan = SqlitePlanInternal.explainQueryPlan
  val explainSteps = SqlitePlanInternal.explainSteps
  val prettyPlan = SqlitePlanInternal.prettyPlan
  val columnNames = SqlitePlanInternal.columnNames
  val paramCount = SqlitePlanInternal.paramCount
  val paramIndex = SqlitePlanInternal.paramIndex
  val isReadOnly = SqlitePlanInternal.isReadOnly
  val step = SqlitePlanInternal.step
  val reset = SqlitePlanInternal.reset
  val close = SqlitePlanInternal.close
end
