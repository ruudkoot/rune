# signature SQLITE_PLAN

[SQLite 3 database engine](../README.md) &rsaquo; Databases &rsaquo; **SQLITE_PLAN**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/sqlite/sqlite\_plan\_sig.sml](../../../../lib/sqlite/sqlite_plan_sig.sml) |

## Synopsis

```sml
signature SQLITE_PLAN
structure SqlitePlan : SQLITE_PLAN
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SqlitePlan`](../str/SqlitePlan.md) | Cost-based SQL query planner (`ANALYZE`, `sqlite_stat1`, index and join selection, `EXPLAIN QUERY PLAN`) and Volcano resumable pull-cursor executor. | [lib/sqlite/sqlite\_plan.sml](../../../../lib/sqlite/sqlite_plan.sml) |

Cost-based SQL query planner (`ANALYZE`, `sqlite_stat1`, index and join
selection, `EXPLAIN QUERY PLAN`) and Volcano resumable pull-cursor executor.

## Interface

<pre>
signature SQLITE_PLAN =
sig
  type <a href="#type-eqp_row">eqp_row</a> =
    {<a href="#fld-eqp_row.id">id</a> : int,
     <a href="#fld-eqp_row.parent">parent</a> : int,
     <a href="#fld-eqp_row.notused">notused</a> : int,
     <a href="#fld-eqp_row.detail">detail</a> : string}
  type <a href="#type-plan_step">plan_step</a> =
    {<a href="#fld-plan_step.addr">addr</a> : int,
     <a href="#fld-plan_step.opcode">opcode</a> : string,
     <a href="#fld-plan_step.p1">p1</a> : int,
     <a href="#fld-plan_step.p2">p2</a> : int,
     <a href="#fld-plan_step.p3">p3</a> : int,
     <a href="#fld-plan_step.p4">p4</a> : string,
     <a href="#fld-plan_step.p5">p5</a> : int,
     <a href="#fld-plan_step.comment">comment</a> : string}
  type <a href="#type-stat1_entry">stat1_entry</a> =
    {<a href="#fld-stat1_entry.table">table</a> : string,
     <a href="#fld-stat1_entry.index">index</a> : string option,
     <a href="#fld-stat1_entry.stat">stat</a> : string}
  type <a href="#type-plan">plan</a>
  type <a href="#type-cursor">cursor</a>
  val <a href="#val-explainqueryplan">explainQueryPlan</a> : plan -&gt; eqp_row list
  val <a href="#val-explainsteps">explainSteps</a> : plan -&gt; plan_step list
  val <a href="#val-prettyplan">prettyPlan</a> : plan -&gt; unit Pretty.doc
  val <a href="#val-columnnames">columnNames</a> : plan -&gt; string list
  val <a href="#val-paramcount">paramCount</a> : plan -&gt; int
  val <a href="#val-paramindex">paramIndex</a> : plan * string -&gt; int option
  val <a href="#val-isreadonly">isReadOnly</a> : plan -&gt; bool
  val <a href="#val-step">step</a> : cursor -&gt; SqliteValue.value vector option
  val <a href="#val-reset">reset</a> : cursor -&gt; unit
  val <a href="#val-close">close</a> : cursor -&gt; unit
end
</pre>

### <a name="type-eqp_row"></a>`eqp_row`

```sml
type eqp_row =
  {id : int,
   parent : int,
   notused : int,
   detail : string}
```

A single row of SQLite `EXPLAIN QUERY PLAN` output.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-eqp_row.id"></a>`id` | `int` |  |
| <a name="fld-eqp_row.parent"></a>`parent` | `int` |  |
| <a name="fld-eqp_row.notused"></a>`notused` | `int` |  |
| <a name="fld-eqp_row.detail"></a>`detail` | `string` |  |

### <a name="type-plan_step"></a>`plan_step`

```sml
type plan_step =
  {addr : int,
   opcode : string,
   p1 : int,
   p2 : int,
   p3 : int,
   p4 : string,
   p5 : int,
   comment : string}
```

A single row of native physical-plan `EXPLAIN` output.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-plan_step.addr"></a>`addr` | `int` |  |
| <a name="fld-plan_step.opcode"></a>`opcode` | `string` |  |
| <a name="fld-plan_step.p1"></a>`p1` | `int` |  |
| <a name="fld-plan_step.p2"></a>`p2` | `int` |  |
| <a name="fld-plan_step.p3"></a>`p3` | `int` |  |
| <a name="fld-plan_step.p4"></a>`p4` | `string` |  |
| <a name="fld-plan_step.p5"></a>`p5` | `int` |  |
| <a name="fld-plan_step.comment"></a>`comment` | `string` |  |

### <a name="type-stat1_entry"></a>`stat1_entry`

```sml
type stat1_entry =
  {table : string,
   index : string option,
   stat : string}
```

Decoded `sqlite_stat1` selectivity row.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stat1_entry.table"></a>`table` | `string` |  |
| <a name="fld-stat1_entry.index"></a>`index` | `string option` |  |
| <a name="fld-stat1_entry.stat"></a>`stat` | `string` |  |

### <a name="type-plan"></a>`plan`

```sml
type plan
```

A compiled, immutable physical query plan.

### <a name="type-cursor"></a>`cursor`

```sml
type cursor
```

A stateful, resumable Volcano pull-iterator execution cursor.

### <a name="val-explainqueryplan"></a>`explainQueryPlan`

```sml
val explainQueryPlan : plan -> eqp_row list
```

`explainQueryPlan p` returns the SQLite-compatible `EXPLAIN QUERY PLAN`
tree for compiled plan `p`.

### <a name="val-explainsteps"></a>`explainSteps`

```sml
val explainSteps : plan -> plan_step list
```

`explainSteps p` returns the structured native physical-plan steps for `p`.

### <a name="val-prettyplan"></a>`prettyPlan`

```sml
val prettyPlan : plan -> unit Pretty.doc
```

`prettyPlan p` renders the physical operator tree of `p` as a [`Pretty.doc`](../../pretty/sig/PRETTY.md#type-doc).

### <a name="val-columnnames"></a>`columnNames`

```sml
val columnNames : plan -> string list
```

`columnNames p` returns the declared output column names of `p`.

### <a name="val-paramcount"></a>`paramCount`

```sml
val paramCount : plan -> int
```

`paramCount p` returns the highest bind-parameter index in `p`.

### <a name="val-paramindex"></a>`paramIndex`

```sml
val paramIndex : plan * string -> int option
```

`paramIndex (p, name)` returns the 1-based parameter index for named
parameter `name` (`:x`, `@x`, `$x`), if present.

### <a name="val-isreadonly"></a>`isReadOnly`

```sml
val isReadOnly : plan -> bool
```

`isReadOnly p` is `true` iff executing `p` cannot modify database state.

### <a name="val-step"></a>`step`

```sml
val step : cursor -> SqliteValue.value vector option
```

`step c` pulls the next result row from cursor `c`, or `NONE` when done.

### <a name="val-reset"></a>`reset`

```sml
val reset : cursor -> unit
```

`reset c` rewinds cursor `c` so it can be re-executed with new bindings.

### <a name="val-close"></a>`close`

```sml
val close : cursor -> unit
```

`close c` releases all B-tree and virtual-table cursors held by `c`.

---

<sub>Generated by runedoc from lib/sqlite/sqlite\_plan\_sig.sml; do not edit.</sub>
