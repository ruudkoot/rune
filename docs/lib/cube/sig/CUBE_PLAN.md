# signature CUBE_PLAN

[Cube](../README.md) &rsaquo; Databases &rsaquo; **CUBE_PLAN**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 13 of 13 entries documented |
| Tests | not listed |
| Source | [lib/cube/cube\_plan\_sig.sml](../../../../lib/cube/cube_plan_sig.sml) |

## Synopsis

```sml
signature CUBE_PLAN
structure CubePlan :> CUBE_PLAN
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CubePlan`](../str/CubePlan.md) | Logical and physical OLAP/MDX query plans, subcube batch descriptors, ROLAP/MOLAP/HOLAP storage routing inspection, and Pretty plan explainers. | [lib/cube/cube\_plan.sml](../../../../lib/cube/cube_plan.sml) |

Logical and physical OLAP/MDX query plans, subcube batch extraction,
ROLAP/MOLAP/HOLAP storage routing decisions, pushed SQL previews, and
plan explainers.

## Contents

[Types](#types) &middot;
[Construction &amp; Diagnostics](#construction--diagnostics)

## Interface

<pre>
signature CUBE_PLAN =
sig
  type <a href="#type-subcube_req">subcube_req</a> = {
    <a href="#fld-subcube_req.measuregroup">measureGroup</a> : string,
    <a href="#fld-subcube_req.measures">measures</a> : string list,
    <a href="#fld-subcube_req.cuboidid">cuboidId</a> : CubeStore.cuboid_id,
    <a href="#fld-subcube_req.dimfilters">dimFilters</a> : (string * CubeDim.member_id list) list
  }
  datatype <a href="#type-plan_node">plan_node</a> =
      <a href="#con-molapcuboidscan">MolapCuboidScan</a> of {
        <a href="#fld-molapcuboidscan.measuregroup">measureGroup</a> : string,
        <a href="#fld-molapcuboidscan.cuboidid">cuboidId</a> : CubeStore.cuboid_id,
        <a href="#fld-molapcuboidscan.layout">layout</a> : CubeStore.cuboid_layout,
        <a href="#fld-molapcuboidscan.exact">exact</a> : bool
      }
    | <a href="#con-rolaprelscan">RolapRelScan</a> of {
        <a href="#fld-rolaprelscan.measuregroup">measureGroup</a> : string,
        <a href="#fld-rolaprelscan.cuboidid">cuboidId</a> : CubeStore.cuboid_id,
        <a href="#fld-rolaprelscan.relplandesc">relPlanDesc</a> : string
      }
    | <a href="#con-rolapsqlitepushdown">RolapSqlitePushdown</a> of {
        <a href="#fld-rolapsqlitepushdown.measuregroup">measureGroup</a> : string,
        <a href="#fld-rolapsqlitepushdown.cuboidid">cuboidId</a> : CubeStore.cuboid_id,
        <a href="#fld-rolapsqlitepushdown.sqlpreview">sqlPreview</a> : string
      }
    | <a href="#con-semiadditivescan">SemiAdditiveScan</a> of {
        <a href="#fld-semiadditivescan.measure">measure</a> : string,
        <a href="#fld-semiadditivescan.aggkind">aggKind</a> : CubeSchema.agg_kind,
        <a href="#fld-semiadditivescan.timedim">timeDim</a> : string,
        <a href="#fld-semiadditivescan.child">child</a> : plan_node
      }
    | <a href="#con-parentchildrollup">ParentChildRollup</a> of {
        <a href="#fld-parentchildrollup.dimrole">dimRole</a> : string,
        <a href="#fld-parentchildrollup.hiername">hierName</a> : string,
        <a href="#fld-parentchildrollup.child">child</a> : plan_node
      }
    | <a href="#con-writebackoverlay">WritebackOverlay</a> of {
        <a href="#fld-writebackoverlay.scenarioname">scenarioName</a> : string,
        <a href="#fld-writebackoverlay.deltacount">deltaCount</a> : int,
        <a href="#fld-writebackoverlay.child">child</a> : plan_node
      }
    | <a href="#con-securityfilter">SecurityFilter</a> of {
        <a href="#fld-securityfilter.rolename">roleName</a> : string,
        <a href="#fld-securityfilter.visualtotals">visualTotals</a> : bool,
        <a href="#fld-securityfilter.child">child</a> : plan_node
      }
    | <a href="#con-calcpasseval">CalcPassEval</a> of {
        <a href="#fld-calcpasseval.calcmembers">calcMembers</a> : string list,
        <a href="#fld-calcpasseval.scopecount">scopeCount</a> : int,
        <a href="#fld-calcpasseval.maxsolveorder">maxSolveOrder</a> : int,
        <a href="#fld-calcpasseval.children">children</a> : plan_node list
      }
    | <a href="#con-axisassemble">AxisAssemble</a> of {
        <a href="#fld-axisassemble.axiscount">axisCount</a> : int,
        <a href="#fld-axisassemble.nonemptyaxes">nonEmptyAxes</a> : int list,
        <a href="#fld-axisassemble.dialect">dialect</a> : CubeSchema.dialect_mode,
        <a href="#fld-axisassemble.child">child</a> : plan_node
      }
    | <a href="#con-drillthroughscan">DrillthroughScan</a> of {
        <a href="#fld-drillthroughscan.measuregroup">measureGroup</a> : string,
        <a href="#fld-drillthroughscan.maxrows">maxRows</a> : int option,
        <a href="#fld-drillthroughscan.pushedsql">pushedSql</a> : string option
      }
  type <a href="#type-t">t</a>
  val <a href="#val-make">make</a> : {
    <a href="#fld-make.cubename">cubeName</a> : string,
    <a href="#fld-make.mode">mode</a> : CubeStore.storage_mode,
    <a href="#fld-make.root">root</a> : plan_node,
    <a href="#fld-make.subcubes">subcubes</a> : subcube_req list,
    <a href="#fld-make.estimatedcost">estimatedCost</a> : real
  } -&gt; t
  val <a href="#val-cubename">cubeName</a> : t -&gt; string
  val <a href="#val-storagemode">storageMode</a> : t -&gt; CubeStore.storage_mode
  val <a href="#val-root">root</a> : t -&gt; plan_node
  val <a href="#val-subcuberequests">subcubeRequests</a> : t -&gt; subcube_req list
  val <a href="#val-estimatedcost">estimatedCost</a> : t -&gt; real
  val <a href="#val-usesmolapcuboid">usesMolapCuboid</a> : t -&gt; bool
  val <a href="#val-usessqlitepushdown">usesSqlitePushdown</a> : t -&gt; bool
  val <a href="#val-explain">explain</a> : t -&gt; string
  val <a href="#val-todoc">toDoc</a> : t -&gt; unit Pretty.doc
end
</pre>

## Types

### <a name="type-subcube_req"></a>`subcube_req`

```sml
type subcube_req = {
  measureGroup : string,
  measures : string list,
  cuboidId : CubeStore.cuboid_id,
  dimFilters : (string * CubeDim.member_id list) list
}
```

Batched subcube coordinate request extracted from query axes and slicer before touching storage.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-subcube_req.measuregroup"></a>`measureGroup` | `string` | Target measure group. |
| <a name="fld-subcube_req.measures"></a>`measures` | `string list` | Base measures required in this batch. |
| <a name="fld-subcube_req.cuboidid"></a>`cuboidId` | `CubeStore.cuboid_id` | Grain needed to answer this batch. |
| <a name="fld-subcube_req.dimfilters"></a>`dimFilters` | `(string * CubeDim.member_id list) list` | Member filters per dimension role. |

### <a name="type-plan_node"></a>`plan_node`

```sml
datatype plan_node =
    MolapCuboidScan of {
      measureGroup : string,
      cuboidId : CubeStore.cuboid_id,
      layout : CubeStore.cuboid_layout,
      exact : bool
    }
  | RolapRelScan of {
      measureGroup : string,
      cuboidId : CubeStore.cuboid_id,
      relPlanDesc : string
    }
  | RolapSqlitePushdown of {
      measureGroup : string,
      cuboidId : CubeStore.cuboid_id,
      sqlPreview : string
    }
  | SemiAdditiveScan of {
      measure : string,
      aggKind : CubeSchema.agg_kind,
      timeDim : string,
      child : plan_node
    }
  | ParentChildRollup of {
      dimRole : string,
      hierName : string,
      child : plan_node
    }
  | WritebackOverlay of {
      scenarioName : string,
      deltaCount : int,
      child : plan_node
    }
  | SecurityFilter of {
      roleName : string,
      visualTotals : bool,
      child : plan_node
    }
  | CalcPassEval of {
      calcMembers : string list,
      scopeCount : int,
      maxSolveOrder : int,
      children : plan_node list
    }
  | AxisAssemble of {
      axisCount : int,
      nonEmptyAxes : int list,
      dialect : CubeSchema.dialect_mode,
      child : plan_node
    }
  | DrillthroughScan of {
      measureGroup : string,
      maxRows : int option,
      pushedSql : string option
    }
```

Physical execution operator tree node for an MDX or OLAP query.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-molapcuboidscan"></a>`MolapCuboidScan` | `{ measureGroup : string, cuboidId : CubeStore.cuboid_id, layout : CubeStore.cuboid_layout, exact : bool }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-molapcuboidscan.measuregroup"></a>`measureGroup` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-molapcuboidscan.cuboidid"></a>`cuboidId` | `CubeStore.cuboid_id` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-molapcuboidscan.layout"></a>`layout` | `CubeStore.cuboid_layout` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-molapcuboidscan.exact"></a>`exact` | `bool` |  |
| <a name="con-rolaprelscan"></a>`RolapRelScan` | `{ measureGroup : string, cuboidId : CubeStore.cuboid_id, relPlanDesc : string }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rolaprelscan.measuregroup"></a>`measureGroup` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rolaprelscan.cuboidid"></a>`cuboidId` | `CubeStore.cuboid_id` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rolaprelscan.relplandesc"></a>`relPlanDesc` | `string` |  |
| <a name="con-rolapsqlitepushdown"></a>`RolapSqlitePushdown` | `{ measureGroup : string, cuboidId : CubeStore.cuboid_id, sqlPreview : string }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rolapsqlitepushdown.measuregroup"></a>`measureGroup` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rolapsqlitepushdown.cuboidid"></a>`cuboidId` | `CubeStore.cuboid_id` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rolapsqlitepushdown.sqlpreview"></a>`sqlPreview` | `string` |  |
| <a name="con-semiadditivescan"></a>`SemiAdditiveScan` | `{ measure : string, aggKind : CubeSchema.agg_kind, timeDim : string, child : plan_node }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-semiadditivescan.measure"></a>`measure` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-semiadditivescan.aggkind"></a>`aggKind` | `CubeSchema.agg_kind` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-semiadditivescan.timedim"></a>`timeDim` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-semiadditivescan.child"></a>`child` | `plan_node` |  |
| <a name="con-parentchildrollup"></a>`ParentChildRollup` | `{ dimRole : string, hierName : string, child : plan_node }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-parentchildrollup.dimrole"></a>`dimRole` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-parentchildrollup.hiername"></a>`hierName` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-parentchildrollup.child"></a>`child` | `plan_node` |  |
| <a name="con-writebackoverlay"></a>`WritebackOverlay` | `{ scenarioName : string, deltaCount : int, child : plan_node }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-writebackoverlay.scenarioname"></a>`scenarioName` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-writebackoverlay.deltacount"></a>`deltaCount` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-writebackoverlay.child"></a>`child` | `plan_node` |  |
| <a name="con-securityfilter"></a>`SecurityFilter` | `{ roleName : string, visualTotals : bool, child : plan_node }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-securityfilter.rolename"></a>`roleName` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-securityfilter.visualtotals"></a>`visualTotals` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-securityfilter.child"></a>`child` | `plan_node` |  |
| <a name="con-calcpasseval"></a>`CalcPassEval` | `{ calcMembers : string list, scopeCount : int, maxSolveOrder : int, children : plan_node list }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-calcpasseval.calcmembers"></a>`calcMembers` | `string list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-calcpasseval.scopecount"></a>`scopeCount` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-calcpasseval.maxsolveorder"></a>`maxSolveOrder` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-calcpasseval.children"></a>`children` | `plan_node list` |  |
| <a name="con-axisassemble"></a>`AxisAssemble` | `{ axisCount : int, nonEmptyAxes : int list, dialect : CubeSchema.dialect_mode, child : plan_node }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-axisassemble.axiscount"></a>`axisCount` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-axisassemble.nonemptyaxes"></a>`nonEmptyAxes` | `int list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-axisassemble.dialect"></a>`dialect` | `CubeSchema.dialect_mode` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-axisassemble.child"></a>`child` | `plan_node` |  |
| <a name="con-drillthroughscan"></a>`DrillthroughScan` | `{ measureGroup : string, maxRows : int option, pushedSql : string option }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-drillthroughscan.measuregroup"></a>`measureGroup` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-drillthroughscan.maxrows"></a>`maxRows` | `int option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-drillthroughscan.pushedsql"></a>`pushedSql` | `string option` |  |

### <a name="type-t"></a>`t`

```sml
type t
```

Compiled OLAP/MDX physical execution plan.

## Construction &amp; Diagnostics

### <a name="val-make"></a>`make`

```sml
val make : {
  cubeName : string,
  mode : CubeStore.storage_mode,
  root : plan_node,
  subcubes : subcube_req list,
  estimatedCost : real
} -> t
```

`make spec` constructs a [`CubePlan.t`](#type-t) from root node, subcube requests, storage mode, and cost estimate.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-make.cubename"></a>`cubeName` | `string` |  |
| <a name="fld-make.mode"></a>`mode` | `CubeStore.storage_mode` |  |
| <a name="fld-make.root"></a>`root` | `plan_node` |  |
| <a name="fld-make.subcubes"></a>`subcubes` | `subcube_req list` |  |
| <a name="fld-make.estimatedcost"></a>`estimatedCost` | `real` |  |

### <a name="val-cubename"></a>`cubeName`

```sml
val cubeName : t -> string
```

`cubeName p` returns the target cube name of `p`.

### <a name="val-storagemode"></a>`storageMode`

```sml
val storageMode : t -> CubeStore.storage_mode
```

`storageMode p` returns the storage mode (`ModeRolap`/`ModeMolap`/`ModeHolap`) used when planning `p`.

### <a name="val-root"></a>`root`

```sml
val root : t -> plan_node
```

`root p` returns the root [`plan_node`](#type-plan_node) of `p`.

### <a name="val-subcuberequests"></a>`subcubeRequests`

```sml
val subcubeRequests : t -> subcube_req list
```

`subcubeRequests p` lists the batched [`subcube_req`](#type-subcube_req)s extracted for `p`.

### <a name="val-estimatedcost"></a>`estimatedCost`

```sml
val estimatedCost : t -> real
```

`estimatedCost p` returns the planner's estimated scan/compute cost for `p`.

### <a name="val-usesmolapcuboid"></a>`usesMolapCuboid`

```sml
val usesMolapCuboid : t -> bool
```

`usesMolapCuboid p` is `true` iff any node in `p` routes to a materialized [`MolapCuboidScan`](#con-molapcuboidscan).

### <a name="val-usessqlitepushdown"></a>`usesSqlitePushdown`

```sml
val usesSqlitePushdown : t -> bool
```

`usesSqlitePushdown p` is `true` iff any node in `p` pushes a subcube batch to [`RolapSqlitePushdown`](#con-rolapsqlitepushdown).

### <a name="val-explain"></a>`explain`

```sml
val explain : t -> string
```

`explain p` renders `p` as a compact multi-line indented text plan tree.

### <a name="val-todoc"></a>`toDoc`

```sml
val toDoc : t -> unit Pretty.doc
```

`toDoc p` renders `p` as a `unit Pretty.doc` for logs and REPL inspection.

---

<sub>Generated by runedoc from lib/cube/cube\_plan\_sig.sml; do not edit.</sub>
