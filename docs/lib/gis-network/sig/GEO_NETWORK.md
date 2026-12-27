# signature GEO_NETWORK

[Geospatial Network Routing and Map-Matching](../README.md) &rsaquo; Geospatial and GIS &rsaquo; **GEO_NETWORK**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 39 of 39 entries documented |
| Tests | not listed |
| Source | [lib/gis/network/geo\_network\_sig.sml](../../../../lib/gis/network/geo_network_sig.sml) |

## Synopsis

```sml
signature GEO_NETWORK
structure GeoNetwork :> GEO_NETWORK
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GeoNetwork`](../str/GeoNetwork.md) | Topological road and waterway network builder backed by `GraphCsr`, `GeoIndex`, and OSM turn-restriction tables (docs/plans/lib/gis.md, M16). | [lib/gis/network/geo\_network.sml](../../../../lib/gis/network/geo_network.sml) |

Topological road and waterway network builder backed by [`GraphCsr`](../../graph/str/GraphCsr.md),
[`GeoIndex`](../../gis/str/GeoIndex.md), and turn-restriction tables for `lib/gis/network`.

**Equivalents** `osmnx` graph model; `pgRouting` topology; `GraphHopper` [`Graph`](../../graph/str/Graph.md).

## Contents

[Network builders](#network-builders) &middot;
[Graph, topology, and spatial accessors](#graph-topology-and-spatial-accessors)

## Interface

<pre>
signature GEO_NETWORK =
sig
  type <a href="#type-node_id">node_id</a> = GraphCsr.node_id
  type <a href="#type-edge_id">edge_id</a> = GraphCsr.edge_id
  datatype <a href="#type-access_mode">access_mode</a> =
      <a href="#con-drive">Drive</a>
    | <a href="#con-bike">Bike</a>
    | <a href="#con-foot">Foot</a>
    | <a href="#con-boat">Boat</a>
    | <a href="#con-allmodes">AllModes</a>
  datatype <a href="#type-restriction_kind">restriction_kind</a> =
      <a href="#con-noleftturn">NoLeftTurn</a>
    | <a href="#con-norightturn">NoRightTurn</a>
    | <a href="#con-nouturn">NoUTurn</a>
    | <a href="#con-nostraighton">NoStraightOn</a>
    | <a href="#con-onlystraighton">OnlyStraightOn</a>
    | <a href="#con-onlyleftturn">OnlyLeftTurn</a>
    | <a href="#con-onlyrightturn">OnlyRightTurn</a>
  type <a href="#type-turn_restriction">turn_restriction</a> = {
    <a href="#fld-turn_restriction.fromedge">fromEdge</a> : edge_id,
    <a href="#fld-turn_restriction.vianode">viaNode</a> : node_id,
    <a href="#fld-turn_restriction.toedge">toEdge</a> : edge_id,
    <a href="#fld-turn_restriction.kind">kind</a> : restriction_kind
  }
  type <a href="#type-edge_attrs">edge_attrs</a> = {
    <a href="#fld-edge_attrs.name">name</a> : string option,
    <a href="#fld-edge_attrs.roadclass">roadClass</a> : string option,
    <a href="#fld-edge_attrs.oneway">oneway</a> : bool,
    <a href="#fld-edge_attrs.maxspeedkmh">maxSpeedKmh</a> : real option,
    <a href="#fld-edge_attrs.access">access</a> : bool,
    <a href="#fld-edge_attrs.tags">tags</a> : (string * string) list
  }
  type <a href="#type-edge_info">edge_info</a> = {
    <a href="#fld-edge_info.id">id</a> : edge_id,
    <a href="#fld-edge_info.src">src</a> : node_id,
    <a href="#fld-edge_info.dst">dst</a> : node_id,
    <a href="#fld-edge_info.lengthmeters">lengthMeters</a> : real,
    <a href="#fld-edge_info.traveltimesec">travelTimeSec</a> : real,
    <a href="#fld-edge_info.maxspeedkmh">maxSpeedKmh</a> : real,
    <a href="#fld-edge_info.roadclass">roadClass</a> : string option,
    <a href="#fld-edge_info.name">name</a> : string option,
    <a href="#fld-edge_info.geom">geom</a> : GeoGeom.t,
    <a href="#fld-edge_info.reverseedge">reverseEdge</a> : edge_id option,
    <a href="#fld-edge_info.tags">tags</a> : (string * string) list
  }
  type <a href="#type-snap_result">snap_result</a> = {
    <a href="#fld-snap_result.edge">edge</a> : edge_id,
    <a href="#fld-snap_result.nearestnode">nearestNode</a> : node_id,
    <a href="#fld-snap_result.coord">coord</a> : GeoGeom.coord,
    <a href="#fld-snap_result.fraction">fraction</a> : real,
    <a href="#fld-snap_result.distmeters">distMeters</a> : real
  }
  type <a href="#type-build_options">build_options</a> = {
    <a href="#fld-build_options.profile">profile</a> : access_mode,
    <a href="#fld-build_options.defaultspeedkmh">defaultSpeedKmh</a> : real,
    <a href="#fld-build_options.splitatintersections">splitAtIntersections</a> : bool,
    <a href="#fld-build_options.maxspeedclampkmh">maxSpeedClampKmh</a> : real
  }
  type <a href="#type-segment_spec">segment_spec</a> = {
    <a href="#fld-segment_spec.src">src</a> : node_id,
    <a href="#fld-segment_spec.dst">dst</a> : node_id,
    <a href="#fld-segment_spec.coords">coords</a> : GeoGeom.coord vector,
    <a href="#fld-segment_spec.forward">forward</a> : bool,
    <a href="#fld-segment_spec.reverse">reverse</a> : bool,
    <a href="#fld-segment_spec.speedkmh">speedKmh</a> : real,
    <a href="#fld-segment_spec.roadclass">roadClass</a> : string option,
    <a href="#fld-segment_spec.name">name</a> : string option,
    <a href="#fld-segment_spec.tags">tags</a> : (string * string) list,
    <a href="#fld-segment_spec.wayid">wayId</a> : IntInf.int option
  }
  type <a href="#type-way_restriction">way_restriction</a> = {
    <a href="#fld-way_restriction.fromway">fromWay</a> : IntInf.int,
    <a href="#fld-way_restriction.vianode">viaNode</a> : node_id,
    <a href="#fld-way_restriction.toway">toWay</a> : IntInf.int,
    <a href="#fld-way_restriction.kind">kind</a> : restriction_kind
  }
  type <a href="#type-t">t</a>
  val <a href="#val-defaultbuildoptions">defaultBuildOptions</a> : build_options
  val <a href="#val-defaultedgeattrs">defaultEdgeAttrs</a> : edge_attrs
  val <a href="#val-fromgeoms">fromGeoms</a> : (GeoGeom.t * edge_attrs) list -&gt; t
  val <a href="#val-fromgeomswith">fromGeomsWith</a> : build_options -&gt; (GeoGeom.t * edge_attrs) list -&gt; t
  val <a href="#val-fromsegments">fromSegments</a> : {
    <a href="#fld-fromsegments.nodes">nodes</a> : GeoGeom.coord vector,
    <a href="#fld-fromsegments.segments">segments</a> : segment_spec list,
    <a href="#fld-fromsegments.wayrestrictions">wayRestrictions</a> : way_restriction list
  } -&gt; t
  val <a href="#val-resolvespeedkmh">resolveSpeedKmh</a> : build_options * (string * string) list * string option -&gt; real
  val <a href="#val-addturnrestriction">addTurnRestriction</a> : t * turn_restriction -&gt; t
  val <a href="#val-addturnrestrictions">addTurnRestrictions</a> : t * turn_restriction list -&gt; t
  val <a href="#val-graph">graph</a> : t -&gt; GraphCsr.t
  val <a href="#val-distancegraph">distanceGraph</a> : t -&gt; GraphCsr.t
  val <a href="#val-nodecount">nodeCount</a> : t -&gt; int
  val <a href="#val-edgecount">edgeCount</a> : t -&gt; int
  val <a href="#val-nodecoord">nodeCoord</a> : t * node_id -&gt; GeoGeom.coord
  val <a href="#val-edgeinfo">edgeInfo</a> : t * edge_id -&gt; edge_info
  val <a href="#val-edgegeom">edgeGeom</a> : t * edge_id -&gt; GeoGeom.t
  val <a href="#val-edgelengthmeters">edgeLengthMeters</a> : t * edge_id -&gt; real
  val <a href="#val-edgetraveltimesec">edgeTravelTimeSec</a> : t * edge_id -&gt; real
  val <a href="#val-edgereverse">edgeReverse</a> : t * edge_id -&gt; edge_id option
  val <a href="#val-maxspeedmps">maxSpeedMps</a> : t -&gt; real
  val <a href="#val-turnrestrictions">turnRestrictions</a> : t -&gt; turn_restriction list
  val <a href="#val-restrictionsfrom">restrictionsFrom</a> : t * edge_id -&gt; turn_restriction list
  val <a href="#val-isturnallowed">isTurnAllowed</a> : t * edge_id * node_id * edge_id -&gt; bool
  val <a href="#val-edgeindex">edgeIndex</a> : t -&gt; edge_id GeoIndex.t
  val <a href="#val-nodeindex">nodeIndex</a> : t -&gt; node_id GeoIndex.t
  val <a href="#val-nearestnode">nearestNode</a> : t * GeoGeom.coord -&gt; {<a href="#fld-nearestnode.node">node</a> : node_id, <a href="#fld-nearestnode.coord">coord</a> : GeoGeom.coord, <a href="#fld-nearestnode.distmeters">distMeters</a> : real} option
  val <a href="#val-nearestedge">nearestEdge</a> : t * GeoGeom.coord -&gt; snap_result option
  val <a href="#val-nearestedges">nearestEdges</a> : t * GeoGeom.coord * real -&gt; snap_result list
end
</pre>

### <a name="type-node_id"></a>`node_id`

```sml
type node_id = GraphCsr.node_id
```

Dense 0-based vertex identifier shared with [`GraphCsr`](../../graph/str/GraphCsr.md).

### <a name="type-edge_id"></a>`edge_id`

```sml
type edge_id = GraphCsr.edge_id
```

Dense 0-based directed edge identifier shared with [`GraphCsr`](../../graph/str/GraphCsr.md).

### <a name="type-access_mode"></a>`access_mode`

```sml
datatype access_mode =
    Drive
  | Bike
  | Foot
  | Boat
  | AllModes
```

Modal profile controlling way filtering, speed defaults, and oneway rules.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-drive"></a>`Drive` |  | Motorized road network honoring oneway and access tags. |
| <a name="con-bike"></a>`Bike` |  | Cycle-accessible roads and cycleways. |
| <a name="con-foot"></a>`Foot` |  | Pedestrian roads, footways, and paths. |
| <a name="con-boat"></a>`Boat` |  | Navigable rivers, canals, and ferry routes. |
| <a name="con-allmodes"></a>`AllModes` |  | All traversable highway and waterway segments. |

### <a name="type-restriction_kind"></a>`restriction_kind`

```sml
datatype restriction_kind =
    NoLeftTurn
  | NoRightTurn
  | NoUTurn
  | NoStraightOn
  | OnlyStraightOn
  | OnlyLeftTurn
  | OnlyRightTurn
```

OSM turn-restriction relation constraint types.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-noleftturn"></a>`NoLeftTurn` |  | Forbidden left turn from `fromEdge` via `viaNode` to `toEdge`. |
| <a name="con-norightturn"></a>`NoRightTurn` |  | Forbidden right turn from `fromEdge` via `viaNode` to `toEdge`. |
| <a name="con-nouturn"></a>`NoUTurn` |  | Forbidden U-turn from `fromEdge` via `viaNode` to `toEdge`. |
| <a name="con-nostraighton"></a>`NoStraightOn` |  | Forbidden straight movement from `fromEdge` via `viaNode` to `toEdge`. |
| <a name="con-onlystraighton"></a>`OnlyStraightOn` |  | Mandatory straight movement onto `toEdge` when arriving on `fromEdge`. |
| <a name="con-onlyleftturn"></a>`OnlyLeftTurn` |  | Mandatory left turn onto `toEdge` when arriving on `fromEdge`. |
| <a name="con-onlyrightturn"></a>`OnlyRightTurn` |  | Mandatory right turn onto `toEdge` when arriving on `fromEdge`. |

### <a name="type-turn_restriction"></a>`turn_restriction`

```sml
type turn_restriction = {
  fromEdge : edge_id,
  viaNode : node_id,
  toEdge : edge_id,
  kind : restriction_kind
}
```

Directed edge-to-edge turn restriction anchored at an intersection node.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-turn_restriction.fromedge"></a>`fromEdge` | `edge_id` |  |
| <a name="fld-turn_restriction.vianode"></a>`viaNode` | `node_id` |  |
| <a name="fld-turn_restriction.toedge"></a>`toEdge` | `edge_id` |  |
| <a name="fld-turn_restriction.kind"></a>`kind` | `restriction_kind` |  |

### <a name="type-edge_attrs"></a>`edge_attrs`

```sml
type edge_attrs = {
  name : string option,
  roadClass : string option,
  oneway : bool,
  maxSpeedKmh : real option,
  access : bool,
  tags : (string * string) list
}
```

Attributes supplied when building a network from [`GeoGeom.LineString`](../../gis/sig/GEO_GEOM.md#con-linestring) features.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-edge_attrs.name"></a>`name` | `string option` |  |
| <a name="fld-edge_attrs.roadclass"></a>`roadClass` | `string option` |  |
| <a name="fld-edge_attrs.oneway"></a>`oneway` | `bool` |  |
| <a name="fld-edge_attrs.maxspeedkmh"></a>`maxSpeedKmh` | `real option` |  |
| <a name="fld-edge_attrs.access"></a>`access` | `bool` |  |
| <a name="fld-edge_attrs.tags"></a>`tags` | `(string * string) list` |  |

### <a name="type-edge_info"></a>`edge_info`

```sml
type edge_info = {
  id : edge_id,
  src : node_id,
  dst : node_id,
  lengthMeters : real,
  travelTimeSec : real,
  maxSpeedKmh : real,
  roadClass : string option,
  name : string option,
  geom : GeoGeom.t,
  reverseEdge : edge_id option,
  tags : (string * string) list
}
```

Metadata and geometry associated with a single directed network edge.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-edge_info.id"></a>`id` | `edge_id` |  |
| <a name="fld-edge_info.src"></a>`src` | `node_id` |  |
| <a name="fld-edge_info.dst"></a>`dst` | `node_id` |  |
| <a name="fld-edge_info.lengthmeters"></a>`lengthMeters` | `real` |  |
| <a name="fld-edge_info.traveltimesec"></a>`travelTimeSec` | `real` |  |
| <a name="fld-edge_info.maxspeedkmh"></a>`maxSpeedKmh` | `real` |  |
| <a name="fld-edge_info.roadclass"></a>`roadClass` | `string option` |  |
| <a name="fld-edge_info.name"></a>`name` | `string option` |  |
| <a name="fld-edge_info.geom"></a>`geom` | `GeoGeom.t` |  |
| <a name="fld-edge_info.reverseedge"></a>`reverseEdge` | `edge_id option` |  |
| <a name="fld-edge_info.tags"></a>`tags` | `(string * string) list` |  |

### <a name="type-snap_result"></a>`snap_result`

```sml
type snap_result = {
  edge : edge_id,
  nearestNode : node_id,
  coord : GeoGeom.coord,
  fraction : real,
  distMeters : real
}
```

Result of projecting a WGS 84 coordinate onto a network edge.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-snap_result.edge"></a>`edge` | `edge_id` |  |
| <a name="fld-snap_result.nearestnode"></a>`nearestNode` | `node_id` |  |
| <a name="fld-snap_result.coord"></a>`coord` | `GeoGeom.coord` |  |
| <a name="fld-snap_result.fraction"></a>`fraction` | `real` |  |
| <a name="fld-snap_result.distmeters"></a>`distMeters` | `real` |  |

### <a name="type-build_options"></a>`build_options`

```sml
type build_options = {
  profile : access_mode,
  defaultSpeedKmh : real,
  splitAtIntersections : bool,
  maxSpeedClampKmh : real
}
```

Configuration for constructing a network from linework or external importers.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-build_options.profile"></a>`profile` | `access_mode` |  |
| <a name="fld-build_options.defaultspeedkmh"></a>`defaultSpeedKmh` | `real` |  |
| <a name="fld-build_options.splitatintersections"></a>`splitAtIntersections` | `bool` |  |
| <a name="fld-build_options.maxspeedclampkmh"></a>`maxSpeedClampKmh` | `real` |  |

### <a name="type-segment_spec"></a>`segment_spec`

```sml
type segment_spec = {
  src : node_id,
  dst : node_id,
  coords : GeoGeom.coord vector,
  forward : bool,
  reverse : bool,
  speedKmh : real,
  roadClass : string option,
  name : string option,
  tags : (string * string) list,
  wayId : IntInf.int option
}
```

Pre-noded segment specification for external network importers such as `GeoNetworkIo`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-segment_spec.src"></a>`src` | `node_id` |  |
| <a name="fld-segment_spec.dst"></a>`dst` | `node_id` |  |
| <a name="fld-segment_spec.coords"></a>`coords` | `GeoGeom.coord vector` |  |
| <a name="fld-segment_spec.forward"></a>`forward` | `bool` |  |
| <a name="fld-segment_spec.reverse"></a>`reverse` | `bool` |  |
| <a name="fld-segment_spec.speedkmh"></a>`speedKmh` | `real` |  |
| <a name="fld-segment_spec.roadclass"></a>`roadClass` | `string option` |  |
| <a name="fld-segment_spec.name"></a>`name` | `string option` |  |
| <a name="fld-segment_spec.tags"></a>`tags` | `(string * string) list` |  |
| <a name="fld-segment_spec.wayid"></a>`wayId` | `IntInf.int option` |  |

### <a name="type-way_restriction"></a>`way_restriction`

```sml
type way_restriction = {
  fromWay : IntInf.int,
  viaNode : node_id,
  toWay : IntInf.int,
  kind : restriction_kind
}
```

External way-level turn restriction referencing way IDs and a resolved via node.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-way_restriction.fromway"></a>`fromWay` | `IntInf.int` |  |
| <a name="fld-way_restriction.vianode"></a>`viaNode` | `node_id` |  |
| <a name="fld-way_restriction.toway"></a>`toWay` | `IntInf.int` |  |
| <a name="fld-way_restriction.kind"></a>`kind` | `restriction_kind` |  |

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable geospatial network combining CSR adjacency, edge geometries, and spatial indexes.

### <a name="val-defaultbuildoptions"></a>`defaultBuildOptions`

```sml
val defaultBuildOptions : build_options
```

Default build options ([`Drive`](#con-drive), `50.0` km/h fallback, `splitAtIntersections = true`).

**Example** `#defaultSpeedKmh defaultBuildOptions > 0.0`

### <a name="val-defaultedgeattrs"></a>`defaultEdgeAttrs`

```sml
val defaultEdgeAttrs : edge_attrs
```

Default attributes for generic `LineString` network edges (bidirectional, 50 km/h).

**Example** `not (#oneway defaultEdgeAttrs) andalso #access defaultEdgeAttrs`

## Network builders

### <a name="val-fromgeoms"></a>`fromGeoms`

```sml
val fromGeoms : (GeoGeom.t * edge_attrs) list -> t
```

`fromGeoms lines` builds a network from `(LineString, edge_attrs)` pairs using [`defaultBuildOptions`](#val-defaultbuildoptions).

Splits lines at shared intersection nodes and same-layer crossings.

**Example** `let val l1 = GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.0, 0.0), GeoGeom.xy (0.02, 0.0)]) val l2 = GeoGeom.lineString (Vector.fromList [GeoGeom.xy (0.01, ~0.01), GeoGeom.xy (0.01, 0.01)]) in nodeCount (fromGeoms [(l1, defaultEdgeAttrs), (l2, defaultEdgeAttrs)]) = 5 end`

### <a name="val-fromgeomswith"></a>`fromGeomsWith`

```sml
val fromGeomsWith : build_options -> (GeoGeom.t * edge_attrs) list -> t
```

`fromGeomsWith opts lines` builds a network from `lines` under explicit `opts`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` on non-finite coordinates or options.

### <a name="val-fromsegments"></a>`fromSegments`

```sml
val fromSegments : {
  nodes : GeoGeom.coord vector,
  segments : segment_spec list,
  wayRestrictions : way_restriction list
} -> t
```

`fromSegments spec` builds a network from pre-noded vertices, segments, and way restrictions.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` on invalid indices, coordinates, or speeds.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromsegments.nodes"></a>`nodes` | `GeoGeom.coord vector` |  |
| <a name="fld-fromsegments.segments"></a>`segments` | `segment_spec list` |  |
| <a name="fld-fromsegments.wayrestrictions"></a>`wayRestrictions` | `way_restriction list` |  |

### <a name="val-resolvespeedkmh"></a>`resolveSpeedKmh`

```sml
val resolveSpeedKmh : build_options * (string * string) list * string option -> real
```

`resolveSpeedKmh (opts, tags, roadClass)` computes a clamped speed in km/h from tags or road class.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` if `opts` has invalid speeds.

### <a name="val-addturnrestriction"></a>`addTurnRestriction`

```sml
val addTurnRestriction : t * turn_restriction -> t
```

`addTurnRestriction (net, tr)` returns `net` with turn restriction `tr` added.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` if node or edge identifiers are out of range.

### <a name="val-addturnrestrictions"></a>`addTurnRestrictions`

```sml
val addTurnRestrictions : t * turn_restriction list -> t
```

`addTurnRestrictions (net, trs)` returns `net` with all turn restrictions in `trs` added.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` if any identifier is out of range.

## Graph, topology, and spatial accessors

### <a name="val-graph"></a>`graph`

```sml
val graph : t -> GraphCsr.t
```

`graph net` returns the directed [`GraphCsr.t`](../../graph/sig/GRAPH_CSR.md#type-t) weighted by travel time in seconds.

### <a name="val-distancegraph"></a>`distanceGraph`

```sml
val distanceGraph : t -> GraphCsr.t
```

`distanceGraph net` returns the directed [`GraphCsr.t`](../../graph/sig/GRAPH_CSR.md#type-t) weighted by edge length in meters.

### <a name="val-nodecount"></a>`nodeCount`

```sml
val nodeCount : t -> int
```

`nodeCount net` returns the number of intersection/endpoint nodes in `net`.

### <a name="val-edgecount"></a>`edgeCount`

```sml
val edgeCount : t -> int
```

`edgeCount net` returns the number of directed edges in `net`.

### <a name="val-nodecoord"></a>`nodeCoord`

```sml
val nodeCoord : t * node_id -> GeoGeom.coord
```

`nodeCoord (net, u)` returns the WGS 84 coordinate `(lon, lat)` of node `u`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` if `u` is out of range.

### <a name="val-edgeinfo"></a>`edgeInfo`

```sml
val edgeInfo : t * edge_id -> edge_info
```

`edgeInfo (net, e)` returns the full [`edge_info`](#type-edge_info) record for directed edge `e`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` if `e` is out of range.

### <a name="val-edgegeom"></a>`edgeGeom`

```sml
val edgeGeom : t * edge_id -> GeoGeom.t
```

`edgeGeom (net, e)` returns the [`GeoGeom.LineString`](../../gis/sig/GEO_GEOM.md#con-linestring) geometry of directed edge `e`.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` if `e` is out of range.

### <a name="val-edgelengthmeters"></a>`edgeLengthMeters`

```sml
val edgeLengthMeters : t * edge_id -> real
```

`edgeLengthMeters (net, e)` returns the geodesic length of edge `e` in meters.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` if `e` is out of range.

### <a name="val-edgetraveltimesec"></a>`edgeTravelTimeSec`

```sml
val edgeTravelTimeSec : t * edge_id -> real
```

`edgeTravelTimeSec (net, e)` returns the travel time of edge `e` in seconds.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` if `e` is out of range.

### <a name="val-edgereverse"></a>`edgeReverse`

```sml
val edgeReverse : t * edge_id -> edge_id option
```

`edgeReverse (net, e)` returns the opposite-direction edge ID if `e` is bidirectional.

**Raises** [`GisError.GisError`](../../gis/sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` if `e` is out of range.

### <a name="val-maxspeedmps"></a>`maxSpeedMps`

```sml
val maxSpeedMps : t -> real
```

`maxSpeedMps net` returns the maximum edge speed across `net` in meters per second.

### <a name="val-turnrestrictions"></a>`turnRestrictions`

```sml
val turnRestrictions : t -> turn_restriction list
```

`turnRestrictions net` returns all turn restrictions registered on `net`.

### <a name="val-restrictionsfrom"></a>`restrictionsFrom`

```sml
val restrictionsFrom : t * edge_id -> turn_restriction list
```

`restrictionsFrom (net, e)` returns all turn restrictions whose `fromEdge` is `e`.

### <a name="val-isturnallowed"></a>`isTurnAllowed`

```sml
val isTurnAllowed : t * edge_id * node_id * edge_id -> bool
```

`isTurnAllowed (net, fromE, viaU, toE)` returns `true` iff traversing `fromE -> viaU -> toE` is permitted.

### <a name="val-edgeindex"></a>`edgeIndex`

```sml
val edgeIndex : t -> edge_id GeoIndex.t
```

`edgeIndex net` returns the [`GeoIndex.t`](../../gis/sig/GEO_INDEX.md#type-t) spatial R-tree mapping bounding boxes to [`edge_id`](#type-edge_id)s.

### <a name="val-nodeindex"></a>`nodeIndex`

```sml
val nodeIndex : t -> node_id GeoIndex.t
```

`nodeIndex net` returns the [`GeoIndex.t`](../../gis/sig/GEO_INDEX.md#type-t) spatial R-tree mapping coordinates to [`node_id`](#type-node_id)s.

### <a name="val-nearestnode"></a>`nearestNode`

```sml
val nearestNode : t * GeoGeom.coord -> {node : node_id, coord : GeoGeom.coord, distMeters : real} option
```

`nearestNode (net, coord)` finds the closest network node to `coord` by geodesic distance.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nearestnode.node"></a>`node` | `node_id` |  |
| <a name="fld-nearestnode.coord"></a>`coord` | `GeoGeom.coord` |  |
| <a name="fld-nearestnode.distmeters"></a>`distMeters` | `real` |  |

### <a name="val-nearestedge"></a>`nearestEdge`

```sml
val nearestEdge : t * GeoGeom.coord -> snap_result option
```

`nearestEdge (net, coord)` projects `coord` onto the closest edge geometry in `net`.

### <a name="val-nearestedges"></a>`nearestEdges`

```sml
val nearestEdges : t * GeoGeom.coord * real -> snap_result list
```

`nearestEdges (net, coord, maxDistMeters)` returns all edges within `maxDistMeters` of `coord`, sorted nearest first.

## See also

[`GEO_ROUTE`](../sig/GEO_ROUTE.md), [`GEO_ISOCHRONE`](../sig/GEO_ISOCHRONE.md), [`GEO_MAP_MATCH`](../sig/GEO_MAP_MATCH.md), `GRAPH_CSR`

---

<sub>Generated by runedoc from lib/gis/network/geo\_network\_sig.sml; do not edit.</sub>
