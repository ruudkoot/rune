# signature CUBE_WRITEBACK

[Cube](../README.md) &rsaquo; Databases &rsaquo; **CUBE_WRITEBACK**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/cube/cube\_writeback\_sig.sml](../../../../lib/cube/cube_writeback_sig.sml) |

## Synopsis

```sml
signature CUBE_WRITEBACK
structure CubeWriteback :> CUBE_WRITEBACK
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CubeWriteback`](../str/CubeWriteback.md) | Immutable persistent what-if scenario overlays and SSAS/XMLA UPDATE CUBE splashing/allocation engine. | [lib/cube/cube\_writeback.sml](../../../../lib/cube/cube_writeback.sml) |

Immutable persistent what-if scenario overlays and SSAS/XMLA `UPDATE CUBE`
splashing/allocation engine supporting all four allocation modes plus custom
weight expressions, exact [`Rational.t`](../../rational/sig/RATIONAL.md#type-t) sum conservation, scenario
fork/diff/merge/rollback, and commit back to [`Rel.t`](../../relation/sig/REL.md#type-t) or [`Sqlite.db`](../../sqlite/sig/SQLITE.md#type-db).

## Contents

[Types &amp; Exceptions](#types--exceptions) &middot;
[Scenario Lifecycle](#scenario-lifecycle) &middot;
[Allocation &amp; Scenario Operations](#allocation--scenario-operations)

## Interface

<pre>
signature CUBE_WRITEBACK =
sig
  type <a href="#type-leaf_coord">leaf_coord</a> = string * (string * CubeDim.member_id) list
  type <a href="#type-scenario">scenario</a>
  type <a href="#type-alloc_result">alloc_result</a> = {
    <a href="#fld-alloc_result.scenario">scenario</a> : scenario,
    <a href="#fld-alloc_result.leavesupdated">leavesUpdated</a> : int,
    <a href="#fld-alloc_result.targetdelta">targetDelta</a> : CubeVal.cell_val,
    <a href="#fld-alloc_result.allocatedsum">allocatedSum</a> : CubeVal.cell_val
  }
  exception <a href="#exn-writebackerror">WritebackError</a> of string
  val <a href="#val-empty">empty</a> : string -&gt; scenario
  val <a href="#val-name">name</a> : scenario -&gt; string
  val <a href="#val-fork">fork</a> : string * scenario -&gt; scenario
  val <a href="#val-deltacount">deltaCount</a> : scenario -&gt; int
  val <a href="#val-lookupdelta">lookupDelta</a> : scenario * leaf_coord -&gt; CubeVal.cell_val
  val <a href="#val-alldeltas">allDeltas</a> : scenario -&gt; (leaf_coord * CubeVal.cell_val) list
  val <a href="#val-allocate">allocate</a> : {
    <a href="#fld-allocate.allocmode">allocMode</a> : MdxAst.alloc_mode,
    <a href="#fld-allocate.precision">precision</a> : CubeSchema.precision_mode,
    <a href="#fld-allocate.currenttotal">currentTotal</a> : CubeVal.cell_val,
    <a href="#fld-allocate.targetvalue">targetValue</a> : CubeVal.cell_val,
    <a href="#fld-allocate.leaves">leaves</a> : (leaf_coord * CubeVal.cell_val * CubeVal.cell_val option) list,
    <a href="#fld-allocate.maxleaves">maxLeaves</a> : int
  } -&gt; scenario -&gt; alloc_result
  val <a href="#val-merge">merge</a> : {<a href="#fld-merge.name">name</a> : string, <a href="#fld-merge.base">base</a> : scenario, <a href="#fld-merge.overlay">overlay</a> : scenario} -&gt; scenario
  val <a href="#val-diff">diff</a> : scenario * scenario -&gt; Rel.t
  val <a href="#val-torel">toRel</a> : scenario -&gt; Rel.t
  val <a href="#val-committosqlite">commitToSqlite</a> : {<a href="#fld-committosqlite.db">db</a> : Sqlite.db, <a href="#fld-committosqlite.tablename">tableName</a> : string, <a href="#fld-committosqlite.scenario">scenario</a> : scenario} -&gt; unit
end
</pre>

## Types &amp; Exceptions

### <a name="type-leaf_coord"></a>`leaf_coord`

```sml
type leaf_coord = string * (string * CubeDim.member_id) list
```

Leaf coordinate key identifying a single base-grain cube cell: `(measureName, [(dimRole, leafMemberId), ...])`.

### <a name="type-scenario"></a>`scenario`

```sml
type scenario
```

Immutable persistent what-if scenario holding signed delta overlays over a base cube.

### <a name="type-alloc_result"></a>`alloc_result`

```sml
type alloc_result = {
  scenario : scenario,
  leavesUpdated : int,
  targetDelta : CubeVal.cell_val,
  allocatedSum : CubeVal.cell_val
}
```

Diagnostic summary of one writeback/splashing allocation step.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-alloc_result.scenario"></a>`scenario` | `scenario` | Updated immutable scenario (parent scenario remains unchanged for instant rollback). |
| <a name="fld-alloc_result.leavesupdated"></a>`leavesUpdated` | `int` | Number of leaf cells modified. |
| <a name="fld-alloc_result.targetdelta"></a>`targetDelta` | `CubeVal.cell_val` | Requested aggregate delta at the target cell. |
| <a name="fld-alloc_result.allocatedsum"></a>`allocatedSum` | `CubeVal.cell_val` | Exact sum of deltas applied across all updated leaves (equals `targetDelta` under exact `Rational.t`). |

### <a name="exn-writebackerror"></a>`WritebackError`

```sml
exception WritebackError of string
```

Raised on allocation violations (zero total weight, exceeded `maxWritebackLeaves`, non-writable measure, or security denial).

## Scenario Lifecycle

### <a name="val-empty"></a>`empty`

```sml
val empty : string -> scenario
```

`empty name` creates an empty named scenario with zero deltas.

### <a name="val-name"></a>`name`

```sml
val name : scenario -> string
```

`name sc` returns the scenario name.

### <a name="val-fork"></a>`fork`

```sml
val fork : string * scenario -> scenario
```

`fork (newName, sc)` creates an O(1) persistent branch of scenario `sc` named `newName`.

### <a name="val-deltacount"></a>`deltaCount`

```sml
val deltaCount : scenario -> int
```

`deltaCount sc` returns the number of non-zero leaf deltas stored in `sc`.

### <a name="val-lookupdelta"></a>`lookupDelta`

```sml
val lookupDelta : scenario * leaf_coord -> CubeVal.cell_val
```

`lookupDelta (sc, coord)` returns the signed delta stored at leaf `coord` (or [`CubeVal.Empty`](../sig/CUBE_VAL.md#con-empty) if untouched).

### <a name="val-alldeltas"></a>`allDeltas`

```sml
val allDeltas : scenario -> (leaf_coord * CubeVal.cell_val) list
```

`allDeltas sc` lists all non-zero `(leaf_coord, delta)` entries in deterministic order.

## Allocation &amp; Scenario Operations

### <a name="val-allocate"></a>`allocate`

```sml
val allocate : {
  allocMode : MdxAst.alloc_mode,
  precision : CubeSchema.precision_mode,
  currentTotal : CubeVal.cell_val,
  targetValue : CubeVal.cell_val,
  leaves : (leaf_coord * CubeVal.cell_val * CubeVal.cell_val option) list,
  maxLeaves : int
} -> scenario -> alloc_result
```

`allocate spec sc` applies a single `UPDATE CUBE`\-style allocation over `leaves` (`(leaf_coord, baseValue, weightOpt)`), respecting `allocMode`, `precision`, and `maxLeaves`.

**Raises** [`WritebackError`](#exn-writebackerror) if `leaves` is empty, exceeds `maxLeaves`, or has zero total weight under weighted allocation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-allocate.allocmode"></a>`allocMode` | `MdxAst.alloc_mode` |  |
| <a name="fld-allocate.precision"></a>`precision` | `CubeSchema.precision_mode` |  |
| <a name="fld-allocate.currenttotal"></a>`currentTotal` | `CubeVal.cell_val` |  |
| <a name="fld-allocate.targetvalue"></a>`targetValue` | `CubeVal.cell_val` |  |
| <a name="fld-allocate.leaves"></a>`leaves` | `(leaf_coord * CubeVal.cell_val * CubeVal.cell_val option) list` |  |
| <a name="fld-allocate.maxleaves"></a>`maxLeaves` | `int` |  |

### <a name="val-merge"></a>`merge`

```sml
val merge : {name : string, base : scenario, overlay : scenario} -> scenario
```

`merge {name, base, overlay}` combines two scenarios by summing leaf deltas (`overlay` applied atop `base`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-merge.name"></a>`name` | `string` |  |
| <a name="fld-merge.base"></a>`base` | `scenario` |  |
| <a name="fld-merge.overlay"></a>`overlay` | `scenario` |  |

### <a name="val-diff"></a>`diff`

```sml
val diff : scenario * scenario -> Rel.t
```

`diff (scA, scB)` computes a columnar [`Rel.t`](../../relation/sig/REL.md#type-t) showing every leaf coordinate whose delta differs between `scA` and `scB`.

### <a name="val-torel"></a>`toRel`

```sml
val toRel : scenario -> Rel.t
```

`toRel sc` materializes all non-zero deltas of `sc` as an audit [`Rel.t`](../../relation/sig/REL.md#type-t).

### <a name="val-committosqlite"></a>`commitToSqlite`

```sml
val commitToSqlite : {db : Sqlite.db, tableName : string, scenario : scenario} -> unit
```

`commitToSqlite {db, tableName, scenario}` writes all scenario delta rows into SQLite writeback table `tableName`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-committosqlite.db"></a>`db` | `Sqlite.db` |  |
| <a name="fld-committosqlite.tablename"></a>`tableName` | `string` |  |
| <a name="fld-committosqlite.scenario"></a>`scenario` | `scenario` |  |

---

<sub>Generated by runedoc from lib/cube/cube\_writeback\_sig.sml; do not edit.</sub>
