# signature CELL_SET

[Cube](../README.md) &rsaquo; Databases &rsaquo; **CELL_SET**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 20 of 20 entries documented |
| Tests | not listed |
| Source | [lib/cube/cell\_set\_sig.sml](../../../../lib/cube/cell_set_sig.sml) |

## Synopsis

```sml
signature CELL_SET
structure CellSet :> CELL_SET
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CellSet`](../str/CellSet.md) | Multi-axis N-dimensional OLAP query result tensor ([`CellSet.t`](#type-t)), execution telemetry, and export bridges to `Rel.t` and `Json.value`. | [lib/cube/cell\_set.sml](../../../../lib/cube/cell_set.sml) |

Multi-axis N-dimensional OLAP query result tensor ([`CellSet.t`](#type-t)), execution
telemetry ([`exec_stats`](#type-exec_stats)), and zero-glue export bridges to [`Rel.t`](../../relation/sig/REL.md#type-t) and
[`Json.value`](../../json/sig/JSON.md#type-value).

## Contents

[Types](#types) &middot;
[Construction &amp; Accessors](#construction--accessors) &middot;
[Ecosystem Export Bridges](#ecosystem-export-bridges)

## Interface

<pre>
signature CELL_SET =
sig
  type <a href="#type-axis_pos">axis_pos</a> = {
    <a href="#fld-axis_pos.ordinal">ordinal</a> : int,
    <a href="#fld-axis_pos.members">members</a> : CubeDim.member_info list
  }
  type <a href="#type-axis">axis</a> = {
    <a href="#fld-axis.axisid">axisId</a> : MdxAst.axis_id,
    <a href="#fld-axis.hierarchies">hierarchies</a> : string list,
    <a href="#fld-axis.positions">positions</a> : axis_pos vector
  }
  type <a href="#type-cell">cell</a> = {
    <a href="#fld-cell.ordinal">ordinal</a> : int,
    <a href="#fld-cell.coords">coords</a> : int list,
    <a href="#fld-cell.value">value</a> : CubeVal.cell_val,
    <a href="#fld-cell.formatted">formatted</a> : string,
    <a href="#fld-cell.formatstring">formatString</a> : string option,
    <a href="#fld-cell.solveorder">solveOrder</a> : int
  }
  type <a href="#type-exec_stats">exec_stats</a> = {
    <a href="#fld-exec_stats.molaphits">molapHits</a> : int,
    <a href="#fld-exec_stats.rolaprelbatches">rolapRelBatches</a> : int,
    <a href="#fld-exec_stats.rolapsqlitebatches">rolapSqliteBatches</a> : int,
    <a href="#fld-exec_stats.sqliterowsfetched">sqliteRowsFetched</a> : int,
    <a href="#fld-exec_stats.calcpasses">calcPasses</a> : int,
    <a href="#fld-exec_stats.cellsevaluated">cellsEvaluated</a> : int,
    <a href="#fld-exec_stats.cellsnonempty">cellsNonEmpty</a> : int,
    <a href="#fld-exec_stats.pushedsqls">pushedSqls</a> : string list
  }
  type <a href="#type-t">t</a>
  exception <a href="#exn-cellbounds">CellBounds</a> of string
  val <a href="#val-make">make</a> : {
    <a href="#fld-make.cubename">cubeName</a> : string,
    <a href="#fld-make.slicer">slicer</a> : CubeDim.member_info list,
    <a href="#fld-make.axes">axes</a> : axis vector,
    <a href="#fld-make.cells">cells</a> : cell vector,
    <a href="#fld-make.stats">stats</a> : exec_stats
  } -&gt; t
  val <a href="#val-cubename">cubeName</a> : t -&gt; string
  val <a href="#val-slicer">slicer</a> : t -&gt; CubeDim.member_info list
  val <a href="#val-axiscount">axisCount</a> : t -&gt; int
  val <a href="#val-axes">axes</a> : t -&gt; axis vector
  val <a href="#val-axisat">axisAt</a> : t * int -&gt; axis
  val <a href="#val-cellcount">cellCount</a> : t -&gt; int
  val <a href="#val-nonemptycount">nonEmptyCount</a> : t -&gt; int
  val <a href="#val-cellat">cellAt</a> : t * int list -&gt; cell
  val <a href="#val-cellbyordinal">cellByOrdinal</a> : t * int -&gt; cell
  val <a href="#val-valueat">valueAt</a> : t * int list -&gt; CubeVal.cell_val
  val <a href="#val-stats">stats</a> : t -&gt; exec_stats
  val <a href="#val-torel">toRel</a> : t -&gt; Rel.t
  val <a href="#val-tojson">toJson</a> : t -&gt; Json.value
end
</pre>

## Types

### <a name="type-axis_pos"></a>`axis_pos`

```sml
type axis_pos = {
  ordinal : int,
  members : CubeDim.member_info list
}
```

Single position (member tuple) along one query axis.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-axis_pos.ordinal"></a>`ordinal` | `int` | 0-based position index along this axis. |
| <a name="fld-axis_pos.members"></a>`members` | `CubeDim.member_info list` | One member per hierarchy projected onto this axis. |

### <a name="type-axis"></a>`axis`

```sml
type axis = {
  axisId : MdxAst.axis_id,
  hierarchies : string list,
  positions : axis_pos vector
}
```

Evaluated query axis (`COLUMNS`, `ROWS`, `PAGES`, ..., `AXIS(n)`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-axis.axisid"></a>`axisId` | `MdxAst.axis_id` | Axis identity. |
| <a name="fld-axis.hierarchies"></a>`hierarchies` | `string list` | Qualified `[Dim].[Hier]` names on this axis. |
| <a name="fld-axis.positions"></a>`positions` | `axis_pos vector` | Ordered tuple positions on this axis. |

### <a name="type-cell"></a>`cell`

```sml
type cell = {
  ordinal : int,
  coords : int list,
  value : CubeVal.cell_val,
  formatted : string,
  formatString : string option,
  solveOrder : int
}
```

Evaluated cell value together with coordinate metadata and formatting.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cell.ordinal"></a>`ordinal` | `int` | Linear cell ordinal (`axis0 + len0 * (axis1 + ...)`). |
| <a name="fld-cell.coords"></a>`coords` | `int list` | Coordinate index on each axis `[i0, i1, ...]`. |
| <a name="fld-cell.value"></a>`value` | `CubeVal.cell_val` | Exact or floating-point value, `Empty`, or `VError`. |
| <a name="fld-cell.formatted"></a>`formatted` | `string` | String produced by `FORMAT_STRING` or default formatting. |
| <a name="fld-cell.formatstring"></a>`formatString` | `string option` | Active `FORMAT_STRING`, if any. |
| <a name="fld-cell.solveorder"></a>`solveOrder` | `int` | Winning `SOLVE_ORDER` pass that produced this cell. |

### <a name="type-exec_stats"></a>`exec_stats`

```sml
type exec_stats = {
  molapHits : int,
  rolapRelBatches : int,
  rolapSqliteBatches : int,
  sqliteRowsFetched : int,
  calcPasses : int,
  cellsEvaluated : int,
  cellsNonEmpty : int,
  pushedSqls : string list
}
```

Execution telemetry recorded when evaluating a [`CellSet`](../str/CellSet.md).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-exec_stats.molaphits"></a>`molapHits` | `int` | Subcube batches served from materialized MOLAP/HOLAP cuboids. |
| <a name="fld-exec_stats.rolaprelbatches"></a>`rolapRelBatches` | `int` | Subcube batches evaluated by in-memory `lib/relation`. |
| <a name="fld-exec_stats.rolapsqlitebatches"></a>`rolapSqliteBatches` | `int` | Subcube batches pushed down to `RelSqlite`. |
| <a name="fld-exec_stats.sqliterowsfetched"></a>`sqliteRowsFetched` | `int` | Total rows pulled across `RelSqlite` cursors. |
| <a name="fld-exec_stats.calcpasses"></a>`calcPasses` | `int` | Number of `SCOPE` / `SOLVE_ORDER` / `CELL CALCULATION` passes run. |
| <a name="fld-exec_stats.cellsevaluated"></a>`cellsEvaluated` | `int` | Total cells evaluated in the result tensor. |
| <a name="fld-exec_stats.cellsnonempty"></a>`cellsNonEmpty` | `int` | Non-empty cells in the result tensor. |
| <a name="fld-exec_stats.pushedsqls"></a>`pushedSqls` | `string list` | Generated SQL statements from `RelSqlite` pushdown, if any. |

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable multi-axis OLAP query result tensor.

### <a name="exn-cellbounds"></a>`CellBounds`

```sml
exception CellBounds of string
```

Raised on out-of-range axis or cell coordinate lookups.

## Construction &amp; Accessors

### <a name="val-make"></a>`make`

```sml
val make : {
  cubeName : string,
  slicer : CubeDim.member_info list,
  axes : axis vector,
  cells : cell vector,
  stats : exec_stats
} -> t
```

`make spec` constructs an immutable [`CellSet.t`](#type-t) from evaluated axes, slicer, cells, and stats.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-make.cubename"></a>`cubeName` | `string` |  |
| <a name="fld-make.slicer"></a>`slicer` | `CubeDim.member_info list` |  |
| <a name="fld-make.axes"></a>`axes` | `axis vector` |  |
| <a name="fld-make.cells"></a>`cells` | `cell vector` |  |
| <a name="fld-make.stats"></a>`stats` | `exec_stats` |  |

### <a name="val-cubename"></a>`cubeName`

```sml
val cubeName : t -> string
```

`cubeName cs` returns the queried cube name.

### <a name="val-slicer"></a>`slicer`

```sml
val slicer : t -> CubeDim.member_info list
```

`slicer cs` returns the effective slicer member tuple.

### <a name="val-axiscount"></a>`axisCount`

```sml
val axisCount : t -> int
```

`axisCount cs` returns the number of axes in `cs`.

### <a name="val-axes"></a>`axes`

```sml
val axes : t -> axis vector
```

`axes cs` returns all evaluated axes in ordinal order.

### <a name="val-axisat"></a>`axisAt`

```sml
val axisAt : t * int -> axis
```

`axisAt (cs, i)` returns axis `i`.

**Raises** [`CellBounds`](#exn-cellbounds) if `i` is out of bounds.

### <a name="val-cellcount"></a>`cellCount`

```sml
val cellCount : t -> int
```

`cellCount cs` returns the total number of cells in `cs`.

### <a name="val-nonemptycount"></a>`nonEmptyCount`

```sml
val nonEmptyCount : t -> int
```

`nonEmptyCount cs` returns the number of non-empty cells in `cs`.

### <a name="val-cellat"></a>`cellAt`

```sml
val cellAt : t * int list -> cell
```

`cellAt (cs, coords)` returns the cell at multi-axis indices `coords`.

**Raises** [`CellBounds`](#exn-cellbounds) if `coords` has wrong arity or out-of-range indices.

### <a name="val-cellbyordinal"></a>`cellByOrdinal`

```sml
val cellByOrdinal : t * int -> cell
```

`cellByOrdinal (cs, ord)` returns the cell at linear ordinal `ord`.

**Raises** [`CellBounds`](#exn-cellbounds) if `ord` is out of range.

### <a name="val-valueat"></a>`valueAt`

```sml
val valueAt : t * int list -> CubeVal.cell_val
```

`valueAt (cs, coords)` returns `#value (cellAt (cs, coords))`.

### <a name="val-stats"></a>`stats`

```sml
val stats : t -> exec_stats
```

`stats cs` returns execution telemetry [`exec_stats`](#type-exec_stats) for `cs`.

## Ecosystem Export Bridges

### <a name="val-torel"></a>`toRel`

```sml
val toRel : t -> Rel.t
```

`toRel cs` flattens multi-axis `cs` into a columnar [`Rel.t`](../../relation/sig/REL.md#type-t) (one column per axis hierarchy + `value` / `formatted`) for piping into `lib/relation`, `lib/csv`, or `lib/plot`.

### <a name="val-tojson"></a>`toJson`

```sml
val toJson : t -> Json.value
```

`toJson cs` encodes `cs` as a structured [`Json.value`](../../json/sig/JSON.md#type-value) object ([`axes`](#val-axes), [`slicer`](#val-slicer), `cells`, [`stats`](#val-stats)).

---

<sub>Generated by runedoc from lib/cube/cell\_set\_sig.sml; do not edit.</sub>
