# signature GRAPH_GEOM

[Graph Visualization](../README.md) &rsaquo; Graphics &rsaquo; **GRAPH_GEOM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 26 of 26 entries documented |
| Tests | not listed |
| Source | [lib/graphviz/graph\_geom\_sig.sml](../../../../lib/graphviz/graph_geom_sig.sml) |

## Synopsis

```sml
signature GRAPH_GEOM
structure GraphGeom :> GRAPH_GEOM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GraphGeom`](../str/GraphGeom.md) | Pure immutable 2D and 3D resolved graph layout geometry, coordinate transforms, bounding boxes, and incremental layout diffing. | [lib/graphviz/graph\_geom.sml](../../../../lib/graphviz/graph_geom.sml) |

Pure immutable 2D and 3D resolved graph layout geometry, coordinate
transforms, bounding boxes, and incremental layout diffing.

## Contents

[Types](#types) &middot;
[Constructors and bounds](#constructors-and-bounds) &middot;
[Coordinate transforms and queries](#coordinate-transforms-and-queries)

## Interface

<pre>
signature GRAPH_GEOM =
sig
  type <a href="#type-node_geom">node_geom</a> = {
    <a href="#fld-node_geom.node">node</a> : Graph.node_id,
    <a href="#fld-node_geom.box">box</a> : Geom2d.box,
    <a href="#fld-node_geom.center">center</a> : Geom2d.point,
    <a href="#fld-node_geom.shape">shape</a> : GraphShape.t
  }
  type <a href="#type-port_geom">port_geom</a> = {
    <a href="#fld-port_geom.node">node</a> : Graph.node_id,
    <a href="#fld-port_geom.port">port</a> : GraphPort.port_id,
    <a href="#fld-port_geom.side">side</a> : GraphPort.port_side,
    <a href="#fld-port_geom.pos">pos</a> : Geom2d.point
  }
  type <a href="#type-cluster_geom">cluster_geom</a> = {
    <a href="#fld-cluster_geom.cluster">cluster</a> : GraphHierarchy.cluster_id,
    <a href="#fld-cluster_geom.box">box</a> : Geom2d.box,
    <a href="#fld-cluster_geom.labelpos">labelPos</a> : Geom2d.point option
  }
  type <a href="#type-edge_geom">edge_geom</a> = {
    <a href="#fld-edge_geom.edge">edge</a> : Graph.edge_id,
    <a href="#fld-edge_geom.segments">segments</a> : Geom2d.segment list,
    <a href="#fld-edge_geom.bendpoints">bendPoints</a> : Geom2d.point list,
    <a href="#fld-edge_geom.junctionpoints">junctionPoints</a> : Geom2d.point list,
    <a href="#fld-edge_geom.srcport">srcPort</a> : GraphPort.port_id option,
    <a href="#fld-edge_geom.dstport">dstPort</a> : GraphPort.port_id option
  }
  datatype <a href="#type-label_owner">label_owner</a> =
      <a href="#con-labelnode">LabelNode</a> of Graph.node_id
    | <a href="#con-labeledge">LabelEdge</a> of Graph.edge_id
    | <a href="#con-labelport">LabelPort</a> of Graph.node_id * GraphPort.port_id
    | <a href="#con-labelcluster">LabelCluster</a> of GraphHierarchy.cluster_id
  type <a href="#type-label_geom">label_geom</a> = {
    <a href="#fld-label_geom.owner">owner</a> : label_owner,
    <a href="#fld-label_geom.text">text</a> : string,
    <a href="#fld-label_geom.box">box</a> : Geom2d.box,
    <a href="#fld-label_geom.anchor">anchor</a> : Geom2d.point,
    <a href="#fld-label_geom.anglerad">angleRad</a> : real,
    <a href="#fld-label_geom.followpath">followPath</a> : Geom2d.segment list option
  }
  type <a href="#type-layout">layout</a> = {
    <a href="#fld-layout.widthpt">widthPt</a> : real,
    <a href="#fld-layout.heightpt">heightPt</a> : real,
    <a href="#fld-layout.nodes">nodes</a> : node_geom vector,
    <a href="#fld-layout.ports">ports</a> : port_geom vector,
    <a href="#fld-layout.clusters">clusters</a> : cluster_geom vector,
    <a href="#fld-layout.edges">edges</a> : edge_geom vector,
    <a href="#fld-layout.labels">labels</a> : label_geom vector,
    <a href="#fld-layout.bounds">bounds</a> : Geom2d.bbox
  }
  type <a href="#type-node_geom3d">node_geom3d</a> = {
    <a href="#fld-node_geom3d.node">node</a> : Graph.node_id,
    <a href="#fld-node_geom3d.pos">pos</a> : Geom3d.point3,
    <a href="#fld-node_geom3d.radius">radius</a> : real,
    <a href="#fld-node_geom3d.shape">shape</a> : GraphShape.t
  }
  type <a href="#type-edge_geom3d">edge_geom3d</a> = {
    <a href="#fld-edge_geom3d.edge">edge</a> : Graph.edge_id,
    <a href="#fld-edge_geom3d.points">points</a> : Geom3d.point3 list
  }
  type <a href="#type-label_geom3d">label_geom3d</a> = {
    <a href="#fld-label_geom3d.owner">owner</a> : label_owner,
    <a href="#fld-label_geom3d.text">text</a> : string,
    <a href="#fld-label_geom3d.pos">pos</a> : Geom3d.point3
  }
  type <a href="#type-layout3d">layout3d</a> = {
    <a href="#fld-layout3d.nodes">nodes</a> : node_geom3d vector,
    <a href="#fld-layout3d.edges">edges</a> : edge_geom3d vector,
    <a href="#fld-layout3d.labels">labels</a> : label_geom3d vector,
    <a href="#fld-layout3d.bounds">bounds</a> : Geom3d.bbox3
  }
  val <a href="#val-emptylayout">emptyLayout</a> : layout
  val <a href="#val-emptylayout3d">emptyLayout3d</a> : layout3d
  val <a href="#val-makelayout">makeLayout</a> : {
    <a href="#fld-makelayout.nodes">nodes</a> : node_geom vector,
    <a href="#fld-makelayout.ports">ports</a> : port_geom vector,
    <a href="#fld-makelayout.clusters">clusters</a> : cluster_geom vector,
    <a href="#fld-makelayout.edges">edges</a> : edge_geom vector,
    <a href="#fld-makelayout.labels">labels</a> : label_geom vector
  } -&gt; layout
  val <a href="#val-makelayout3d">makeLayout3d</a> : {
    <a href="#fld-makelayout3d.nodes">nodes</a> : node_geom3d vector,
    <a href="#fld-makelayout3d.edges">edges</a> : edge_geom3d vector,
    <a href="#fld-makelayout3d.labels">labels</a> : label_geom3d vector
  } -&gt; layout3d
  val <a href="#val-computebounds">computeBounds</a> : layout -&gt; Geom2d.bbox
  val <a href="#val-computebounds3d">computeBounds3d</a> : layout3d -&gt; Geom3d.bbox3
  val <a href="#val-transformlayout">transformLayout</a> : Geom2d.matrix -&gt; layout -&gt; layout
  val <a href="#val-translatelayout">translateLayout</a> : real * real -&gt; layout -&gt; layout
  val <a href="#val-fittobox">fitToBox</a> : Geom2d.box * {<a href="#fld-fittobox.marginpt">marginPt</a> : real, <a href="#fld-fittobox.preserveaspect">preserveAspect</a> : bool} -&gt; layout -&gt; layout
  val <a href="#val-transformlayout3d">transformLayout3d</a> : Geom3d.mat4 -&gt; layout3d -&gt; layout3d
  val <a href="#val-findnode">findNode</a> : layout * Graph.node_id -&gt; node_geom option
  val <a href="#val-findedge">findEdge</a> : layout * Graph.edge_id -&gt; edge_geom option
  val <a href="#val-findcluster">findCluster</a> : layout * GraphHierarchy.cluster_id -&gt; cluster_geom option
  val <a href="#val-findport">findPort</a> : layout * Graph.node_id * GraphPort.port_id -&gt; port_geom option
  val <a href="#val-layoutdiff">layoutDiff</a> : layout * layout -&gt; Geom2d.bbox
end
</pre>

## Types

### <a name="type-node_geom"></a>`node_geom`

```sml
type node_geom = {
  node : Graph.node_id,
  box : Geom2d.box,
  center : Geom2d.point,
  shape : GraphShape.t
}
```

Resolved 2D geometry for a single node.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-node_geom.node"></a>`node` | `Graph.node_id` |  |
| <a name="fld-node_geom.box"></a>`box` | `Geom2d.box` |  |
| <a name="fld-node_geom.center"></a>`center` | `Geom2d.point` |  |
| <a name="fld-node_geom.shape"></a>`shape` | `GraphShape.t` |  |

### <a name="type-port_geom"></a>`port_geom`

```sml
type port_geom = {
  node : Graph.node_id,
  port : GraphPort.port_id,
  side : GraphPort.port_side,
  pos : Geom2d.point
}
```

Resolved 2D attachment geometry for a single node port.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-port_geom.node"></a>`node` | `Graph.node_id` |  |
| <a name="fld-port_geom.port"></a>`port` | `GraphPort.port_id` |  |
| <a name="fld-port_geom.side"></a>`side` | `GraphPort.port_side` |  |
| <a name="fld-port_geom.pos"></a>`pos` | `Geom2d.point` |  |

### <a name="type-cluster_geom"></a>`cluster_geom`

```sml
type cluster_geom = {
  cluster : GraphHierarchy.cluster_id,
  box : Geom2d.box,
  labelPos : Geom2d.point option
}
```

Resolved 2D container geometry for a compound cluster.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cluster_geom.cluster"></a>`cluster` | `GraphHierarchy.cluster_id` |  |
| <a name="fld-cluster_geom.box"></a>`box` | `Geom2d.box` |  |
| <a name="fld-cluster_geom.labelpos"></a>`labelPos` | `Geom2d.point option` |  |

### <a name="type-edge_geom"></a>`edge_geom`

```sml
type edge_geom = {
  edge : Graph.edge_id,
  segments : Geom2d.segment list,
  bendPoints : Geom2d.point list,
  junctionPoints : Geom2d.point list,
  srcPort : GraphPort.port_id option,
  dstPort : GraphPort.port_id option
}
```

Resolved 2D routed geometry for a single edge.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-edge_geom.edge"></a>`edge` | `Graph.edge_id` |  |
| <a name="fld-edge_geom.segments"></a>`segments` | `Geom2d.segment list` |  |
| <a name="fld-edge_geom.bendpoints"></a>`bendPoints` | `Geom2d.point list` |  |
| <a name="fld-edge_geom.junctionpoints"></a>`junctionPoints` | `Geom2d.point list` |  |
| <a name="fld-edge_geom.srcport"></a>`srcPort` | `GraphPort.port_id option` |  |
| <a name="fld-edge_geom.dstport"></a>`dstPort` | `GraphPort.port_id option` |  |

### <a name="type-label_owner"></a>`label_owner`

```sml
datatype label_owner =
    LabelNode of Graph.node_id
  | LabelEdge of Graph.edge_id
  | LabelPort of Graph.node_id * GraphPort.port_id
  | LabelCluster of GraphHierarchy.cluster_id
```

Graph element owning a placed label.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-labelnode"></a>`LabelNode` | `Graph.node_id` |  |
| <a name="con-labeledge"></a>`LabelEdge` | `Graph.edge_id` |  |
| <a name="con-labelport"></a>`LabelPort` | `Graph.node_id * GraphPort.port_id` |  |
| <a name="con-labelcluster"></a>`LabelCluster` | `GraphHierarchy.cluster_id` |  |

### <a name="type-label_geom"></a>`label_geom`

```sml
type label_geom = {
  owner : label_owner,
  text : string,
  box : Geom2d.box,
  anchor : Geom2d.point,
  angleRad : real,
  followPath : Geom2d.segment list option
}
```

Resolved 2D geometry for a placed node, edge, port, or cluster label.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-label_geom.owner"></a>`owner` | `label_owner` |  |
| <a name="fld-label_geom.text"></a>`text` | `string` |  |
| <a name="fld-label_geom.box"></a>`box` | `Geom2d.box` |  |
| <a name="fld-label_geom.anchor"></a>`anchor` | `Geom2d.point` |  |
| <a name="fld-label_geom.anglerad"></a>`angleRad` | `real` |  |
| <a name="fld-label_geom.followpath"></a>`followPath` | `Geom2d.segment list option` |  |

### <a name="type-layout"></a>`layout`

```sml
type layout = {
  widthPt : real,
  heightPt : real,
  nodes : node_geom vector,
  ports : port_geom vector,
  clusters : cluster_geom vector,
  edges : edge_geom vector,
  labels : label_geom vector,
  bounds : Geom2d.bbox
}
```

Complete immutable 2D resolved graph layout.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-layout.widthpt"></a>`widthPt` | `real` |  |
| <a name="fld-layout.heightpt"></a>`heightPt` | `real` |  |
| <a name="fld-layout.nodes"></a>`nodes` | `node_geom vector` |  |
| <a name="fld-layout.ports"></a>`ports` | `port_geom vector` |  |
| <a name="fld-layout.clusters"></a>`clusters` | `cluster_geom vector` |  |
| <a name="fld-layout.edges"></a>`edges` | `edge_geom vector` |  |
| <a name="fld-layout.labels"></a>`labels` | `label_geom vector` |  |
| <a name="fld-layout.bounds"></a>`bounds` | `Geom2d.bbox` |  |

### <a name="type-node_geom3d"></a>`node_geom3d`

```sml
type node_geom3d = {
  node : Graph.node_id,
  pos : Geom3d.point3,
  radius : real,
  shape : GraphShape.t
}
```

Resolved 3D geometry for a single node.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-node_geom3d.node"></a>`node` | `Graph.node_id` |  |
| <a name="fld-node_geom3d.pos"></a>`pos` | `Geom3d.point3` |  |
| <a name="fld-node_geom3d.radius"></a>`radius` | `real` |  |
| <a name="fld-node_geom3d.shape"></a>`shape` | `GraphShape.t` |  |

### <a name="type-edge_geom3d"></a>`edge_geom3d`

```sml
type edge_geom3d = {
  edge : Graph.edge_id,
  points : Geom3d.point3 list
}
```

Resolved 3D polyline geometry for a single edge.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-edge_geom3d.edge"></a>`edge` | `Graph.edge_id` |  |
| <a name="fld-edge_geom3d.points"></a>`points` | `Geom3d.point3 list` |  |

### <a name="type-label_geom3d"></a>`label_geom3d`

```sml
type label_geom3d = {
  owner : label_owner,
  text : string,
  pos : Geom3d.point3
}
```

Resolved 3D anchor geometry for a placed label.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-label_geom3d.owner"></a>`owner` | `label_owner` |  |
| <a name="fld-label_geom3d.text"></a>`text` | `string` |  |
| <a name="fld-label_geom3d.pos"></a>`pos` | `Geom3d.point3` |  |

### <a name="type-layout3d"></a>`layout3d`

```sml
type layout3d = {
  nodes : node_geom3d vector,
  edges : edge_geom3d vector,
  labels : label_geom3d vector,
  bounds : Geom3d.bbox3
}
```

Complete immutable 3D resolved graph layout.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-layout3d.nodes"></a>`nodes` | `node_geom3d vector` |  |
| <a name="fld-layout3d.edges"></a>`edges` | `edge_geom3d vector` |  |
| <a name="fld-layout3d.labels"></a>`labels` | `label_geom3d vector` |  |
| <a name="fld-layout3d.bounds"></a>`bounds` | `Geom3d.bbox3` |  |

## Constructors and bounds

### <a name="val-emptylayout"></a>`emptyLayout`

```sml
val emptyLayout : layout
```

Empty 2D layout with zero dimensions and [`Geom2d.EmptyBox`](../../geom2d/sig/GEOM2D.md#con-emptybox) bounds.

**Example** `Vector.length (#nodes emptyLayout) = 0 andalso (case #bounds emptyLayout of Geom2d.EmptyBox => true | _ => false)`

### <a name="val-emptylayout3d"></a>`emptyLayout3d`

```sml
val emptyLayout3d : layout3d
```

Empty 3D layout with [`Geom3d.EmptyBox3`](../../geom3d/sig/GEOM3D.md#con-emptybox3) bounds.

**Example** `Vector.length (#nodes emptyLayout3d) = 0 andalso (case #bounds emptyLayout3d of Geom3d.EmptyBox3 => true | _ => false)`

### <a name="val-makelayout"></a>`makeLayout`

```sml
val makeLayout : {
  nodes : node_geom vector,
  ports : port_geom vector,
  clusters : cluster_geom vector,
  edges : edge_geom vector,
  labels : label_geom vector
} -> layout
```

`makeLayout spec` builds a 2D [`layout`](#type-layout) and computes its tight `bounds`, `widthPt`, and `heightPt`.

**Example** `let val ng = {node = 0, box = {minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 10.0}, center = Geom2d.pt (10.0, 5.0), shape = GraphShape.Box} val l = makeLayout {nodes = Vector.fromList [ng], ports = Vector.fromList [], clusters = Vector.fromList [], edges = Vector.fromList [], labels = Vector.fromList []} in Real.== (#widthPt l, 20.0) andalso Real.== (#heightPt l, 10.0) end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makelayout.nodes"></a>`nodes` | `node_geom vector` |  |
| <a name="fld-makelayout.ports"></a>`ports` | `port_geom vector` |  |
| <a name="fld-makelayout.clusters"></a>`clusters` | `cluster_geom vector` |  |
| <a name="fld-makelayout.edges"></a>`edges` | `edge_geom vector` |  |
| <a name="fld-makelayout.labels"></a>`labels` | `label_geom vector` |  |

### <a name="val-makelayout3d"></a>`makeLayout3d`

```sml
val makeLayout3d : {
  nodes : node_geom3d vector,
  edges : edge_geom3d vector,
  labels : label_geom3d vector
} -> layout3d
```

`makeLayout3d spec` builds a 3D [`layout3d`](#type-layout3d) and computes its tight 3D bounding box.

**Example** `let val ng = {node = 0, pos = Geom3d.pt3 (1.0, 2.0, 3.0), radius = 0.5, shape = GraphShape.Circle} val l = makeLayout3d {nodes = Vector.fromList [ng], edges = Vector.fromList [], labels = Vector.fromList []} in case #bounds l of Geom3d.Box3 _ => true | Geom3d.EmptyBox3 => false end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makelayout3d.nodes"></a>`nodes` | `node_geom3d vector` |  |
| <a name="fld-makelayout3d.edges"></a>`edges` | `edge_geom3d vector` |  |
| <a name="fld-makelayout3d.labels"></a>`labels` | `label_geom3d vector` |  |

### <a name="val-computebounds"></a>`computeBounds`

```sml
val computeBounds : layout -> Geom2d.bbox
```

`computeBounds lay` computes the tight 2D bounding box across all nodes, ports, clusters, edges, and labels.

**Example** `case computeBounds emptyLayout of Geom2d.EmptyBox => true | _ => false`

### <a name="val-computebounds3d"></a>`computeBounds3d`

```sml
val computeBounds3d : layout3d -> Geom3d.bbox3
```

`computeBounds3d lay` computes the tight 3D bounding box across all nodes, edges, and labels.

**Example** `case computeBounds3d emptyLayout3d of Geom3d.EmptyBox3 => true | _ => false`

## Coordinate transforms and queries

### <a name="val-transformlayout"></a>`transformLayout`

```sml
val transformLayout : Geom2d.matrix -> layout -> layout
```

`transformLayout m lay` applies 2D affine matrix `m` to every geometric element in `lay`.

**Example** `let val ng = {node = 0, box = {minX = 0.0, minY = 0.0, maxX = 10.0, maxY = 10.0}, center = Geom2d.pt (5.0, 5.0), shape = GraphShape.Box} val l = transformLayout (Geom2d.translate (10.0, 20.0)) (makeLayout {nodes = Vector.fromList [ng], ports = Vector.fromList [], clusters = Vector.fromList [], edges = Vector.fromList [], labels = Vector.fromList []}) in case findNode (l, 0) of SOME n => Real.== (#x (#center n), 15.0) | NONE => false end`

### <a name="val-translatelayout"></a>`translateLayout`

```sml
val translateLayout : real * real -> layout -> layout
```

`translateLayout (dx, dy) lay` translates every element in `lay` by `(dx, dy)`.

**Example** `let val ng = {node = 0, box = {minX = 0.0, minY = 0.0, maxX = 10.0, maxY = 10.0}, center = Geom2d.pt (5.0, 5.0), shape = GraphShape.Box} val l = translateLayout (3.0, 4.0) (makeLayout {nodes = Vector.fromList [ng], ports = Vector.fromList [], clusters = Vector.fromList [], edges = Vector.fromList [], labels = Vector.fromList []}) in case findNode (l, 0) of SOME n => Real.== (#y (#center n), 9.0) | NONE => false end`

### <a name="val-fittobox"></a>`fitToBox`

```sml
val fitToBox : Geom2d.box * {marginPt : real, preserveAspect : bool} -> layout -> layout
```

`fitToBox (targetBox, opts) lay` scales and centers `lay` to fit inside `targetBox` with `#marginPt opts`.

**Example** `let val ng = {node = 0, box = {minX = 0.0, minY = 0.0, maxX = 100.0, maxY = 50.0}, center = Geom2d.pt (50.0, 25.0), shape = GraphShape.Box} val l = fitToBox ({minX = 0.0, minY = 0.0, maxX = 200.0, maxY = 200.0}, {marginPt = 0.0, preserveAspect = true}) (makeLayout {nodes = Vector.fromList [ng], ports = Vector.fromList [], clusters = Vector.fromList [], edges = Vector.fromList [], labels = Vector.fromList []}) in Real.abs (#widthPt l - 200.0) < 1.0e~9 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fittobox.marginpt"></a>`marginPt` | `real` |  |
| <a name="fld-fittobox.preserveaspect"></a>`preserveAspect` | `bool` |  |

### <a name="val-transformlayout3d"></a>`transformLayout3d`

```sml
val transformLayout3d : Geom3d.mat4 -> layout3d -> layout3d
```

`transformLayout3d m lay` applies 4x4 homogeneous transform `m` to every node, edge, and label in `lay`.

**Example** `let val ng = {node = 0, pos = Geom3d.origin3, radius = 1.0, shape = GraphShape.Circle} val l = transformLayout3d (Geom3d.translate4 (1.0, 2.0, 3.0)) (makeLayout3d {nodes = Vector.fromList [ng], edges = Vector.fromList [], labels = Vector.fromList []}) in Real.== (#z (#pos (Vector.sub (#nodes l, 0))), 3.0) end`

### <a name="val-findnode"></a>`findNode`

```sml
val findNode : layout * Graph.node_id -> node_geom option
```

`findNode (lay, u)` returns the [`node_geom`](#type-node_geom) for vertex `u`, or `NONE` if absent.

**Example** `not (Option.isSome (findNode (emptyLayout, 0)))`

### <a name="val-findedge"></a>`findEdge`

```sml
val findEdge : layout * Graph.edge_id -> edge_geom option
```

`findEdge (lay, e)` returns the [`edge_geom`](#type-edge_geom) for edge `e`, or `NONE` if absent.

**Example** `not (Option.isSome (findEdge (emptyLayout, 0)))`

### <a name="val-findcluster"></a>`findCluster`

```sml
val findCluster : layout * GraphHierarchy.cluster_id -> cluster_geom option
```

`findCluster (lay, c)` returns the [`cluster_geom`](#type-cluster_geom) for cluster `c`, or `NONE` if absent.

**Example** `not (Option.isSome (findCluster (emptyLayout, 0)))`

### <a name="val-findport"></a>`findPort`

```sml
val findPort : layout * Graph.node_id * GraphPort.port_id -> port_geom option
```

`findPort (lay, u, pid)` returns the [`port_geom`](#type-port_geom) for `(u, pid)`, or `NONE` if absent.

**Example** `not (Option.isSome (findPort (emptyLayout, 0, "p")))`

### <a name="val-layoutdiff"></a>`layoutDiff`

```sml
val layoutDiff : layout * layout -> Geom2d.bbox
```

`layoutDiff (l1, l2)` computes the tight bounding box enclosing all elements that moved, resized, appeared, or disappeared between `l1` and `l2`.

**Example** `case layoutDiff (emptyLayout, emptyLayout) of Geom2d.EmptyBox => true | _ => false`

---

<sub>Generated by runedoc from lib/graphviz/graph\_geom\_sig.sml; do not edit.</sub>
