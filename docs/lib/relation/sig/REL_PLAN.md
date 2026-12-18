# signature REL_PLAN

[Relation](../README.md) &rsaquo; Databases &rsaquo; **REL_PLAN**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 18 of 18 entries documented |
| Tests | not listed |
| Source | [lib/relation/rel\_plan\_sig.sml](../../../../lib/relation/rel_plan_sig.sml) |

## Synopsis

```sml
signature REL_PLAN
structure RelPlan : REL_PLAN
```

| Implementation |  | Source |
| --- | --- | --- |
| [`RelPlan`](../str/RelPlan.md) | Pluggable external database/storage backend protocol, lazy relational-algebra query plans, algebraic and physical query optimizer (projection pruning, predicate/join pushdown, hybrid SQL/UDF splitting, lattice rollup, and automatic cyclic multi-way WCOJ dispatch), and plan explainers. | [lib/relation/rel\_opt.sml](../../../../lib/relation/rel_opt.sml) |

Pluggable external database/storage backend protocol, lazy relational-algebra
query plans, algebraic and physical query optimizer (projection pruning,
predicate/join pushdown, hybrid SQL/UDF splitting, lattice rollup, and
automatic cyclic multi-way WCOJ dispatch), and plan explainers.

## Contents

[Types](#types) &middot;
[Defaults &amp; Plan Construction / Optimization](#defaults--plan-construction--optimization)

## Interface

<pre>
signature REL_PLAN =
sig
  type <a href="#type-backend_caps">backend_caps</a> = {
    <a href="#fld-backend_caps.pushfilter">pushFilter</a> : bool,
    <a href="#fld-backend_caps.pushproject">pushProject</a> : bool,
    <a href="#fld-backend_caps.pushjoin">pushJoin</a> : bool,
    <a href="#fld-backend_caps.pushgroupby">pushGroupBy</a> : bool,
    <a href="#fld-backend_caps.pushgroupingsets">pushGroupingSets</a> : bool,
    <a href="#fld-backend_caps.pushsort">pushSort</a> : bool,
    <a href="#fld-backend_caps.pushlimit">pushLimit</a> : bool,
    <a href="#fld-backend_caps.pushdistinct">pushDistinct</a> : bool
  }
  type <a href="#type-exec_telemetry">exec_telemetry</a> = {
    <a href="#fld-exec_telemetry.rowsfetched">rowsFetched</a> : int,
    <a href="#fld-exec_telemetry.pushedfilter">pushedFilter</a> : bool,
    <a href="#fld-exec_telemetry.pushedjoin">pushedJoin</a> : bool,
    <a href="#fld-exec_telemetry.pushedgroupby">pushedGroupBy</a> : bool,
    <a href="#fld-exec_telemetry.pushedcols">pushedCols</a> : string list,
    <a href="#fld-exec_telemetry.pushedlimit">pushedLimit</a> : int option,
    <a href="#fld-exec_telemetry.backenddetail">backendDetail</a> : string
  }
  datatype <a href="#type-join_kind">join_kind</a> =
      <a href="#con-joininner">JoinInner</a>
    | <a href="#con-joinleft">JoinLeft</a>
    | <a href="#con-joinright">JoinRight</a>
    | <a href="#con-joinfull">JoinFull</a>
    | <a href="#con-joinsemi">JoinSemi</a>
    | <a href="#con-joinanti">JoinAnti</a>
  datatype <a href="#type-push_op">push_op</a> =
      <a href="#con-pushfilter">PushFilter</a> of bool RelExpr.t
    | <a href="#con-pushproject">PushProject</a> of string list
    | <a href="#con-pushjoin">PushJoin</a> of {<a href="#fld-pushjoin.kind">kind</a> : join_kind, <a href="#fld-pushjoin.right">right</a> : backend_source, <a href="#fld-pushjoin.on">on</a> : (string * string) list}
    | <a href="#con-pushgroupby">PushGroupBy</a> of {<a href="#fld-pushgroupby.by">by</a> : RelCol.any_col list, <a href="#fld-pushgroupby.aggs">aggs</a> : RelExpr.agg list}
    | <a href="#con-pushsort">PushSort</a> of RelExpr.sort_spec list
    | <a href="#con-pushlimit">PushLimit</a> of int
    | <a href="#con-pushdistinct">PushDistinct</a>
  and <a href="#type-backend_source">backend_source</a> = <a href="#con-backendsource">BackendSource</a> of {
    <a href="#fld-backendsource.backendid">backendId</a> : string,
    <a href="#fld-backendsource.schema">schema</a> : (string * RelCol.col_kind) list,
    <a href="#fld-backendsource.caps">caps</a> : backend_caps,
    <a href="#fld-backendsource.trypush">tryPush</a> : push_op -&gt; backend_source option,
    <a href="#fld-backendsource.execute">execute</a> : unit -&gt; RelCol.col_data list * int * exec_telemetry,
    <a href="#fld-backendsource.describe">describe</a> : unit -&gt; string
  }
  type <a href="#type-opt_config">opt_config</a> = {
    <a href="#fld-opt_config.pruneprojections">pruneProjections</a> : bool,
    <a href="#fld-opt_config.pushpredicates">pushPredicates</a> : bool,
    <a href="#fld-opt_config.fusefilters">fuseFilters</a> : bool,
    <a href="#fld-opt_config.pushtobackends">pushToBackends</a> : bool,
    <a href="#fld-opt_config.latticerollup">latticeRollup</a> : bool,
    <a href="#fld-opt_config.autocyclicwcoj">autoCyclicWcoj</a> : bool
  }
  type <a href="#type-proj_item">proj_item</a>
  type <a href="#type-plan">plan</a>
  val <a href="#val-defaultconfig">defaultConfig</a> : opt_config
  val <a href="#val-emptytelemetry">emptyTelemetry</a> : exec_telemetry
  val <a href="#val-colassign">colAssign</a> : 'a RelCol.col -&gt; 'a RelExpr.t -&gt; proj_item
  val <a href="#val-externalscan">externalScan</a> : backend_source -&gt; plan
  val <a href="#val-optimize">optimize</a> : plan -&gt; plan
  val <a href="#val-optimizewith">optimizeWith</a> : opt_config -&gt; plan -&gt; plan
  val <a href="#val-inferschema">inferSchema</a> : plan -&gt; (string * RelCol.col_kind option) list
  val <a href="#val-usescyclicwcoj">usesCyclicWcoj</a> : plan -&gt; bool
  val <a href="#val-tostring">toString</a> : plan -&gt; string
  val <a href="#val-todoc">toDoc</a> : plan -&gt; unit Pretty.doc
end
</pre>

## Types

### <a name="type-backend_caps"></a>`backend_caps`

```sml
type backend_caps = {
  pushFilter : bool,
  pushProject : bool,
  pushJoin : bool,
  pushGroupBy : bool,
  pushGroupingSets : bool,
  pushSort : bool,
  pushLimit : bool,
  pushDistinct : bool
}
```

Pushdown capabilities advertised by an external backend (such as [`RelSqlite`](../str/RelSqlite.md) or a future Postgres/Parquet/`lib/cube` backend).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-backend_caps.pushfilter"></a>`pushFilter` | `bool` | Backend can execute pushable [`RelExpr`](../str/RelExpr.md) filter predicates. |
| <a name="fld-backend_caps.pushproject"></a>`pushProject` | `bool` | Backend can prune/project columns at scan time. |
| <a name="fld-backend_caps.pushjoin"></a>`pushJoin` | `bool` | Backend can push inner/left joins between two sources sharing the same `backendId`. |
| <a name="fld-backend_caps.pushgroupby"></a>`pushGroupBy` | `bool` | Backend can push `GROUP BY` \+ SQL aggregates. |
| <a name="fld-backend_caps.pushgroupingsets"></a>`pushGroupingSets` | `bool` | Backend natively supports `GROUPING SETS`/`ROLLUP`/`CUBE`. |
| <a name="fld-backend_caps.pushsort"></a>`pushSort` | `bool` | Backend can push `ORDER BY`. |
| <a name="fld-backend_caps.pushlimit"></a>`pushLimit` | `bool` | Backend can push `LIMIT`/`OFFSET`. |
| <a name="fld-backend_caps.pushdistinct"></a>`pushDistinct` | `bool` | Backend can push `DISTINCT`. |

### <a name="type-exec_telemetry"></a>`exec_telemetry`

```sml
type exec_telemetry = {
  rowsFetched : int,
  pushedFilter : bool,
  pushedJoin : bool,
  pushedGroupBy : bool,
  pushedCols : string list,
  pushedLimit : int option,
  backendDetail : string
}
```

Execution telemetry returned by an external backend scan or pushdown query.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-exec_telemetry.rowsfetched"></a>`rowsFetched` | `int` | Actual rows pulled across the backend cursor boundary. |
| <a name="fld-exec_telemetry.pushedfilter"></a>`pushedFilter` | `bool` | `true` if a filter predicate was pushed to the backend. |
| <a name="fld-exec_telemetry.pushedjoin"></a>`pushedJoin` | `bool` | `true` if a join was pushed to the backend. |
| <a name="fld-exec_telemetry.pushedgroupby"></a>`pushedGroupBy` | `bool` | `true` if aggregation was pushed to the backend. |
| <a name="fld-exec_telemetry.pushedcols"></a>`pushedCols` | `string list` | Exact column names requested from the backend after pruning. |
| <a name="fld-exec_telemetry.pushedlimit"></a>`pushedLimit` | `int option` | Row limit pushed to the backend, if any. |
| <a name="fld-exec_telemetry.backenddetail"></a>`backendDetail` | `string` | Backend-specific query text (e.g., generated SQL) or scan summary. |

### <a name="type-join_kind"></a>`join_kind`

```sml
datatype join_kind =
    JoinInner
  | JoinLeft
  | JoinRight
  | JoinFull
  | JoinSemi
  | JoinAnti
```

Join kind for logical plans and backend pushdown negotiation.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-joininner"></a>`JoinInner` |  | Inner equijoin. |
| <a name="con-joinleft"></a>`JoinLeft` |  | Left outer equijoin. |
| <a name="con-joinright"></a>`JoinRight` |  | Right outer equijoin. |
| <a name="con-joinfull"></a>`JoinFull` |  | Full outer equijoin. |
| <a name="con-joinsemi"></a>`JoinSemi` |  | Left semijoin. |
| <a name="con-joinanti"></a>`JoinAnti` |  | Left antijoin. |

### <a name="type-push_op"></a>`push_op`

```sml
datatype push_op =
    PushFilter of bool RelExpr.t
  | PushProject of string list
  | PushJoin of {kind : join_kind, right : backend_source, on : (string * string) list}
  | PushGroupBy of {by : RelCol.any_col list, aggs : RelExpr.agg list}
  | PushSort of RelExpr.sort_spec list
  | PushLimit of int
  | PushDistinct
```

Logical pushdown operation offered by [`RelPlan.optimize`](#val-optimize) to an external [`backend_source`](#type-backend_source).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-pushfilter"></a>`PushFilter` | `bool RelExpr.t` |  |
| <a name="con-pushproject"></a>`PushProject` | `string list` |  |
| <a name="con-pushjoin"></a>`PushJoin` | `{kind : join_kind, right : backend_source, on : (string * string) list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pushjoin.kind"></a>`kind` | `join_kind` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pushjoin.right"></a>`right` | `backend_source` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pushjoin.on"></a>`on` | `(string * string) list` |  |
| <a name="con-pushgroupby"></a>`PushGroupBy` | `{by : RelCol.any_col list, aggs : RelExpr.agg list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pushgroupby.by"></a>`by` | `RelCol.any_col list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-pushgroupby.aggs"></a>`aggs` | `RelExpr.agg list` |  |
| <a name="con-pushsort"></a>`PushSort` | `RelExpr.sort_spec list` |  |
| <a name="con-pushlimit"></a>`PushLimit` | `int` |  |
| <a name="con-pushdistinct"></a>`PushDistinct` |  |  |

### <a name="type-backend_source"></a>`backend_source`

```sml
datatype backend_source = BackendSource of {
  backendId : string,
  schema : (string * RelCol.col_kind) list,
  caps : backend_caps,
  tryPush : push_op -> backend_source option,
  execute : unit -> RelCol.col_data list * int * exec_telemetry,
  describe : unit -> string
}
```

Abstract pluggable external data source (`lib/sqlite`, streaming CSV, remote SQL, or future `lib/cube` cuboid).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-backendsource"></a>`BackendSource` | `{ backendId : string, schema : (string * RelCol.col_kind) list, caps : backend_caps, tryPush : push_op -> backend_source option, execute : unit -> RelCol.col_data list * int * exec_telemetry, describe : unit -> string }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-backendsource.backendid"></a>`backendId` | `string` | Connection/instance identity for safe same-backend join pushdown. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-backendsource.schema"></a>`schema` | `(string * RelCol.col_kind) list` | Output column names and kinds. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-backendsource.caps"></a>`caps` | `backend_caps` | Supported pushdown capabilities. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-backendsource.trypush"></a>`tryPush` | `push_op -> backend_source option` | Attempts to fold [`push_op`](#type-push_op) into the backend query. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-backendsource.execute"></a>`execute` | `unit -> RelCol.col_data list * int * exec_telemetry` | Executes the pushed query and yields columns, row count, and telemetry. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-backendsource.describe"></a>`describe` | `unit -> string` | Human-readable summary for `explain`. |

### <a name="type-opt_config"></a>`opt_config`

```sml
type opt_config = {
  pruneProjections : bool,
  pushPredicates : bool,
  fuseFilters : bool,
  pushToBackends : bool,
  latticeRollup : bool,
  autoCyclicWcoj : bool
}
```

Optimizer configuration flags.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-opt_config.pruneprojections"></a>`pruneProjections` | `bool` | Eliminate dead columns down to scans. |
| <a name="fld-opt_config.pushpredicates"></a>`pushPredicates` | `bool` | Push filters below joins/projections and split hybrid SQL/UDF predicates. |
| <a name="fld-opt_config.fusefilters"></a>`fuseFilters` | `bool` | Fuse adjacent filters and projections. |
| <a name="fld-opt_config.pushtobackends"></a>`pushToBackends` | `bool` | Negotiate `tryPush` with `ExternalScan` backends. |
| <a name="fld-opt_config.latticerollup"></a>`latticeRollup` | `bool` | Share bottom-up scans across `GroupingSets`/`Rollup`/`Cube` cuboids. |
| <a name="fld-opt_config.autocyclicwcoj"></a>`autoCyclicWcoj` | `bool` | Rewrite cyclic multi-way equi-join subtrees onto CSR Leapfrog Triejoin (`WcojNode`). |

### <a name="type-proj_item"></a>`proj_item`

```sml
type proj_item
```

Single column assignment item for `withCols`.

### <a name="type-plan"></a>`plan`

```sml
type plan
```

Lazy logical or optimized physical query plan.

## Defaults &amp; Plan Construction / Optimization

### <a name="val-defaultconfig"></a>`defaultConfig`

```sml
val defaultConfig : opt_config
```

Default optimizer configuration with all passes enabled, including automatic cyclic WCOJ dispatch.

### <a name="val-emptytelemetry"></a>`emptyTelemetry`

```sml
val emptyTelemetry : exec_telemetry
```

Empty execution telemetry record (`rowsFetched = 0`).

### <a name="val-colassign"></a>`colAssign`

```sml
val colAssign : 'a RelCol.col -> 'a RelExpr.t -> proj_item
```

`colAssign c e` pairs output column witness `c` with typed expression `e` for `withCols`.

### <a name="val-externalscan"></a>`externalScan`

```sml
val externalScan : backend_source -> plan
```

`externalScan src` wraps a pluggable [`backend_source`](#type-backend_source) as a lazy plan leaf.

### <a name="val-optimize"></a>`optimize`

```sml
val optimize : plan -> plan
```

`optimize p` runs `optimizeWith defaultConfig p`.

### <a name="val-optimizewith"></a>`optimizeWith`

```sml
val optimizeWith : opt_config -> plan -> plan
```

`optimizeWith cfg p` rewrites logical plan `p` according to `cfg` while preserving exact relational semantics.

### <a name="val-inferschema"></a>`inferSchema`

```sml
val inferSchema : plan -> (string * RelCol.col_kind option) list
```

`inferSchema p` derives the output `(columnName, colKind option)` list of `p` without executing it.

### <a name="val-usescyclicwcoj"></a>`usesCyclicWcoj`

```sml
val usesCyclicWcoj : plan -> bool
```

`usesCyclicWcoj p` is `true` iff `p` contains an automatically dispatched `WcojNode` for a cyclic multi-way join.

### <a name="val-tostring"></a>`toString`

```sml
val toString : plan -> string
```

`toString p` renders `p` as a compact indented plan tree string.

### <a name="val-todoc"></a>`toDoc`

```sml
val toDoc : plan -> unit Pretty.doc
```

`toDoc p` renders `p` as a [`Pretty.doc`](../../pretty/sig/PRETTY.md#type-doc) tree for logs and REPL inspection.

---

<sub>Generated by runedoc from lib/relation/rel\_plan\_sig.sml; do not edit.</sub>
