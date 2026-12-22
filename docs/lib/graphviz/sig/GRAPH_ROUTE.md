# signature GRAPH_ROUTE

[Graph Visualization](../README.md) &rsaquo; Graphics &rsaquo; **GRAPH_ROUTE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 18 of 18 entries documented |
| Tests | not listed |
| Source | [lib/graphviz/graph\_route\_sig.sml](../../../../lib/graphviz/graph_route_sig.sml) |

## Synopsis

```sml
signature GRAPH_ROUTE
structure GraphRoute :> GRAPH_ROUTE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GraphRoute`](../str/GraphRoute.md) | Edge routing, self-loop, parallel-fan, visibility polyline, funnel spline, orthogonal channel/bus, octilinear routing, and Holten/FDEB edge bundling. | [lib/graphviz/graph\_route.sml](../../../../lib/graphviz/graph_route.sml) |

Edge routing, self-loop, parallel-fan, visibility polyline, funnel spline,
orthogonal channel/bus, octilinear routing, and Holten/FDEB edge bundling.

## Contents

[Types](#types) &middot;
[Defaults](#defaults) &middot;
[Edge routing entry points](#edge-routing-entry-points) &middot;
[Edge bundling](#edge-bundling)

## Interface

<pre>
signature GRAPH_ROUTE =
sig
  datatype <a href="#type-mode">mode</a> =
      <a href="#con-routestraight">RouteStraight</a>
    | <a href="#con-routecurved">RouteCurved</a>
    | <a href="#con-routeparallelfan">RouteParallelFan</a>
    | <a href="#con-routeselfloop">RouteSelfLoop</a>
    | <a href="#con-routevisibility">RouteVisibility</a>
    | <a href="#con-routefunnelspline">RouteFunnelSpline</a>
    | <a href="#con-routeorthochannel">RouteOrthoChannel</a>
    | <a href="#con-routeorthobus">RouteOrthoBus</a>
    | <a href="#con-routeoctilinear">RouteOctilinear</a>
  type <a href="#type-curved_options">curved_options</a> = {
    <a href="#fld-curved_options.inangledeg">inAngleDeg</a> : real option,
    <a href="#fld-curved_options.outangledeg">outAngleDeg</a> : real option,
    <a href="#fld-curved_options.bendleftdeg">bendLeftDeg</a> : real option,
    <a href="#fld-curved_options.bendrightdeg">bendRightDeg</a> : real option,
    <a href="#fld-curved_options.looseness">looseness</a> : real
  }
  type <a href="#type-self_loop_options">self_loop_options</a> = {
    <a href="#fld-self_loop_options.compass">compass</a> : GraphPort.compass option,
    <a href="#fld-self_loop_options.angledeg">angleDeg</a> : real option,
    <a href="#fld-self_loop_options.radiuspt">radiusPt</a> : real,
    <a href="#fld-self_loop_options.spreaddeg">spreadDeg</a> : real
  }
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.mode">mode</a> : mode,
    <a href="#fld-options.curved">curved</a> : curved_options,
    <a href="#fld-options.edgecurve">edgeCurve</a> : Graph.edge_id -&gt; curved_options option,
    <a href="#fld-options.selfloop">selfLoop</a> : self_loop_options,
    <a href="#fld-options.edgeselfloop">edgeSelfLoop</a> : Graph.edge_id -&gt; self_loop_options option,
    <a href="#fld-options.fanspacingpt">fanSpacingPt</a> : real,
    <a href="#fld-options.obstaclepaddingpt">obstaclePaddingPt</a> : real,
    <a href="#fld-options.portstubpt">portStubPt</a> : real,
    <a href="#fld-options.bendpenaltypt">bendPenaltyPt</a> : real,
    <a href="#fld-options.crossingpenaltypt">crossingPenaltyPt</a> : real,
    <a href="#fld-options.splinetension">splineTension</a> : real,
    <a href="#fld-options.clipendpoints">clipEndpoints</a> : bool,
    <a href="#fld-options.edgeports">edgePorts</a> : Graph.edge_id -&gt; (GraphPort.port_id option * GraphPort.port_id option) option,
    <a href="#fld-options.limits">limits</a> : GraphVizLimits.limits
  }
  type <a href="#type-holten_options">holten_options</a> = {
    <a href="#fld-holten_options.beta">beta</a> : real,
    <a href="#fld-holten_options.samples">samples</a> : int,
    <a href="#fld-holten_options.clustercenteroverride">clusterCenterOverride</a> : (GraphHierarchy.cluster_id * Geom2d.point) list
  }
  type <a href="#type-fdeb_options">fdeb_options</a> = {
    <a href="#fld-fdeb_options.cycles">cycles</a> : int,
    <a href="#fld-fdeb_options.initialsteps">initialSteps</a> : int,
    <a href="#fld-fdeb_options.stepsize">stepSize</a> : real,
    <a href="#fld-fdeb_options.compatibilitythreshold">compatibilityThreshold</a> : real,
    <a href="#fld-fdeb_options.springconstant">springConstant</a> : real,
    <a href="#fld-fdeb_options.initialsubdivisions">initialSubdivisions</a> : int
  }
  val <a href="#val-defaultcurved">defaultCurved</a> : curved_options
  val <a href="#val-defaultselfloop">defaultSelfLoop</a> : self_loop_options
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-withmode">withMode</a> : mode -&gt; options -&gt; options
  val <a href="#val-defaultholten">defaultHolten</a> : holten_options
  val <a href="#val-defaultfdeb">defaultFdeb</a> : fdeb_options
  val <a href="#val-routeedges">routeEdges</a> : options -&gt; ('n, 'e) Graph.t * GraphGeom.layout -&gt; GraphGeom.layout
  val <a href="#val-routeedgelist">routeEdgeList</a> : options -&gt; ('n, 'e) Graph.t * GraphGeom.layout -&gt; GraphGeom.edge_geom vector
  val <a href="#val-routeselfloop">routeSelfLoop</a> : {
    <a href="#fld-routeselfloop.edge">edge</a> : Graph.edge_id,
    <a href="#fld-routeselfloop.node">node</a> : GraphGeom.node_geom,
    <a href="#fld-routeselfloop.portpos">portPos</a> : Geom2d.point option,
    <a href="#fld-routeselfloop.portid">portId</a> : GraphPort.port_id option,
    <a href="#fld-routeselfloop.slotindex">slotIndex</a> : int,
    <a href="#fld-routeselfloop.slotcount">slotCount</a> : int,
    <a href="#fld-routeselfloop.loopopts">loopOpts</a> : self_loop_options
  } -&gt; GraphGeom.edge_geom
  val <a href="#val-clipedgeendpoints">clipEdgeEndpoints</a> : {
    <a href="#fld-clipedgeendpoints.src">src</a> : GraphGeom.node_geom,
    <a href="#fld-clipedgeendpoints.dst">dst</a> : GraphGeom.node_geom,
    <a href="#fld-clipedgeendpoints.srcport">srcPort</a> : Geom2d.point option,
    <a href="#fld-clipedgeendpoints.dstport">dstPort</a> : Geom2d.point option,
    <a href="#fld-clipedgeendpoints.segments">segments</a> : Geom2d.segment list
  } -&gt; Geom2d.segment list
  val <a href="#val-bundlehierarchical">bundleHierarchical</a> : holten_options -&gt; ('n, 'e) Graph.t * GraphHierarchy.t * GraphGeom.layout -&gt; GraphGeom.layout
  val <a href="#val-bundleforcedirected">bundleForceDirected</a> : fdeb_options -&gt; ('n, 'e) Graph.t * GraphGeom.layout -&gt; GraphGeom.layout
end
</pre>

## Types

### <a name="type-mode"></a>`mode`

```sml
datatype mode =
    RouteStraight
  | RouteCurved
  | RouteParallelFan
  | RouteSelfLoop
  | RouteVisibility
  | RouteFunnelSpline
  | RouteOrthoChannel
  | RouteOrthoBus
  | RouteOctilinear
```

Edge routing algorithm family.

![Comparison of funnel spline routing around obstacles, orthogonal bus routing with junctions, and Holten hierarchical edge bundling.](../fig/GRAPH_ROUTE-type-mode-routing.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val tf = FontBook.latinModernPair
  val gObs = Graph.fromEdges Graph.Directed {
    nodes = [0, 1, 2],
    edges = [(0, 2, ())]
  }
  fun mkBox (id, cx, cy, w, h, shp) : GraphGeom.node_geom = {
    node = id,
    box = {minX = cx - 0.5 * w, minY = cy - 0.5 * h, maxX = cx + 0.5 * w, maxY = cy + 0.5 * h},
    center = Geom2d.pt (cx, cy),
    shape = shp
  }
  val obsLay0 = GraphGeom.makeLayout {
    nodes = Vector.fromList [
      mkBox (0, 26.0, 72.0, 26.0, 22.0, GraphShape.RoundedBox),
      mkBox (1, 90.0, 72.0, 34.0, 38.0, GraphShape.Diamond),
      mkBox (2, 154.0, 72.0, 26.0, 22.0, GraphShape.RoundedBox)
    ],
    ports = Vector.fromList [],
    clusters = Vector.fromList [],
    edges = Vector.fromList [],
    labels = Vector.fromList []
  }
  val obsLay = routeEdges (withMode RouteFunnelSpline defaultOptions) (gObs, obsLay0)
  val gBus = Graph.fromEdges Graph.Directed {
    nodes = [0, 1, 2, 3],
    edges = [(0, 1, ()), (0, 2, ()), (0, 3, ())]
  }
  val busLay0 = GraphGeom.makeLayout {
    nodes = Vector.fromList [
      mkBox (0, 212.0, 72.0, 26.0, 22.0, GraphShape.Box),
      mkBox (1, 348.0, 34.0, 26.0, 20.0, GraphShape.Box),
      mkBox (2, 348.0, 72.0, 26.0, 20.0, GraphShape.Box),
      mkBox (3, 348.0, 110.0, 26.0, 20.0, GraphShape.Box)
    ],
    ports = Vector.fromList [],
    clusters = Vector.fromList [],
    edges = Vector.fromList [],
    labels = Vector.fromList []
  }
  val busLay = routeEdges (withMode RouteOrthoBus defaultOptions) (gBus, busLay0)
  val gHol = Graph.fromEdges Graph.Directed {
    nodes = [0, 1, 2, 3, 4, 5],
    edges = [(0, 3, ()), (0, 4, ()), (1, 4, ()), (1, 5, ()), (2, 5, ()), (2, 3, ())]
  }
  val hHol = GraphHierarchy.fromTree {
    root = 0,
    children = fn 0 => [1, 2] | _ => [],
    nodeCluster = fn u => if u < 3 then 1 else 2,
    clusterCount = 3,
    nodeCount = 6
  }
  val holLay0 = GraphGeom.makeLayout {
    nodes = Vector.fromList [
      mkBox (0, 56.0, 174.0, 22.0, 18.0, GraphShape.Circle),
      mkBox (1, 56.0, 212.0, 22.0, 18.0, GraphShape.Circle),
      mkBox (2, 56.0, 250.0, 22.0, 18.0, GraphShape.Circle),
      mkBox (3, 336.0, 174.0, 22.0, 18.0, GraphShape.Circle),
      mkBox (4, 336.0, 212.0, 22.0, 18.0, GraphShape.Circle),
      mkBox (5, 336.0, 250.0, 22.0, 18.0, GraphShape.Circle)
    ],
    ports = Vector.fromList [],
    clusters = Vector.fromList [
      {cluster = 0, box = {minX = 180.0, minY = 200.0, maxX = 212.0, maxY = 224.0}, labelPos = NONE},
      {cluster = 1, box = {minX = 108.0, minY = 190.0, maxX = 148.0, maxY = 234.0}, labelPos = NONE},
      {cluster = 2, box = {minX = 244.0, minY = 190.0, maxX = 284.0, maxY = 234.0}, labelPos = NONE}
    ],
    edges = Vector.fromList [],
    labels = Vector.fromList []
  }
  val holLay = bundleHierarchical defaultHolten (gHol, hHol, holLay0)
  fun drawEdges (lay : GraphGeom.layout, col) =
    Vector.foldr (fn (eg : GraphGeom.edge_geom, acc) =>
      let
        val s = Draw.Stroke {
          contours = [#segments eg],
          style = {widthPt = 1.4, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0},
          paint = Draw.Solid col
        }
        val jns = List.map (fn jp =>
          Draw.Fill {
            contours = DrawPath.circle (jp, 2.6),
            rule = Draw.NonZero,
            paint = Draw.Solid col
          }) (#junctionPoints eg)
      in
        s :: (jns @ acc)
      end) [] (#edges lay)
  fun drawNodes (lay : GraphGeom.layout) =
    Vector.foldr (fn (ng : GraphGeom.node_geom, acc) =>
      GraphShape.render {
        shape = #shape ng,
        box = #box ng,
        fill = SOME (Draw.Solid (Color.fromRgb8 (236, 243, 252))),
        stroke = SOME (Draw.Solid (Color.fromRgb8 (45, 85, 145))),
        strokeStyle = {widthPt = 1.1, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
      } :: acc) [] (#nodes lay)
  fun title (x, y, txt) =
    let
      val p = FontLayout.layoutParagraph {
        book = book, typeface = tf, sizePt = 8.5, maxWidthPt = NONE,
        lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
        wrap = FontLayout.NoWrap, align = FontLayout.AlignLeft, tabularNums = true
      } txt
    in
      Draw.Paragraph {origin = Geom2d.pt (x, y), paragraph = p, paint = Draw.Solid Color.black}
    end
in
  {
    widthPt = 392.0,
    heightPt = 280.0,
    background = SOME Color.white,
    root = Draw.Group (
      [
        title (14.0, 10.0, "Funnel Spline (Obstacle Avoidance)"),
        title (200.0, 10.0, "Orthogonal Bus + Junctions"),
        title (14.0, 142.0, "Holten Hierarchical Edge Bundling")
      ]
      @ drawEdges (obsLay, Color.fromRgb8 (45, 115, 175))
      @ drawNodes obsLay
      @ drawEdges (busLay, Color.fromRgb8 (55, 140, 95))
      @ drawNodes busLay
      @ drawEdges (holLay, Color.fromRgb8 (155, 70, 125))
      @ drawNodes holLay
    )
  }
end
```

</details>

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-routestraight"></a>`RouteStraight` |  | Clipped straight segments between node boundaries or ports. |
| <a name="con-routecurved"></a>`RouteCurved` |  | TikZ-style cubic Bezier curves with `in`/`out`/`bendLeft`/`bendRight`. |
| <a name="con-routeparallelfan"></a>`RouteParallelFan` |  | Symmetric separation of parallel multi-edges between node pairs. |
| <a name="con-routeselfloop"></a>`RouteSelfLoop` |  | Self-loop teardrop curves anchored at requested compass or angles. |
| <a name="con-routevisibility"></a>`RouteVisibility` |  | Shortest obstacle-avoiding polylines over `Geom2dMesh.visibilityGraph`. |
| <a name="con-routefunnelspline"></a>`RouteFunnelSpline` |  | Triangulated-channel funnel B-splines/cubics avoiding all obstacles. |
| <a name="con-routeorthochannel"></a>`RouteOrthoChannel` |  | A\* Hanan-grid orthogonal channel routing with bend/crossing penalties. |
| <a name="con-routeorthobus"></a>`RouteOrthoBus` |  | Shared-trunk orthogonal bus routing with explicit `junctionPoints`. |
| <a name="con-routeoctilinear"></a>`RouteOctilinear` |  | Schematic 45-degree-multiple A\* octilinear routing. |

### <a name="type-curved_options"></a>`curved_options`

```sml
type curved_options = {
  inAngleDeg : real option,
  outAngleDeg : real option,
  bendLeftDeg : real option,
  bendRightDeg : real option,
  looseness : real
}
```

TikZ-style cubic Bezier bending parameters for [`RouteCurved`](#con-routecurved) or per-edge overrides.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-curved_options.inangledeg"></a>`inAngleDeg` | `real option` |  |
| <a name="fld-curved_options.outangledeg"></a>`outAngleDeg` | `real option` |  |
| <a name="fld-curved_options.bendleftdeg"></a>`bendLeftDeg` | `real option` |  |
| <a name="fld-curved_options.bendrightdeg"></a>`bendRightDeg` | `real option` |  |
| <a name="fld-curved_options.looseness"></a>`looseness` | `real` |  |

### <a name="type-self_loop_options"></a>`self_loop_options`

```sml
type self_loop_options = {
  compass : GraphPort.compass option,
  angleDeg : real option,
  radiusPt : real,
  spreadDeg : real
}
```

Self-loop placement parameters for loops `(u, u)`.

![TikZ-style RouteCurved arcs, RouteParallelFan multi-edges, and multi-slot routeSelfLoop teardrops.](../fig/GRAPH_ROUTE-type-self_loop_options.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val gFan = Graph.fromEdges Graph.Directed {
    nodes = [0, 1],
    edges = [(0, 1, ()), (0, 1, ()), (0, 1, ()), (1, 0, ())]
  }
  fun mkN (id, cx, cy, w, h, shp) : GraphGeom.node_geom = {
    node = id,
    box = {minX = cx - 0.5 * w, minY = cy - 0.5 * h, maxX = cx + 0.5 * w, maxY = cy + 0.5 * h},
    center = Geom2d.pt (cx, cy),
    shape = shp
  }
  val n0 = mkN (0, 48.0, 82.0, 32.0, 24.0, GraphShape.RoundedBox)
  val n1 = mkN (1, 180.0, 82.0, 32.0, 24.0, GraphShape.RoundedBox)
  val fanLay0 = GraphGeom.makeLayout {
    nodes = Vector.fromList [n0, n1],
    ports = Vector.fromList [], clusters = Vector.fromList [],
    edges = Vector.fromList [], labels = Vector.fromList []
  }
  val fanLay = routeEdges (withMode RouteParallelFan defaultOptions) (gFan, fanLay0)
  val nLoop = mkN (2, 296.0, 88.0, 34.0, 26.0, GraphShape.Circle)
  val loops = [
    routeSelfLoop {edge = 0, node = nLoop, portPos = NONE, portId = NONE, slotIndex = 0, slotCount = 3, loopOpts = {compass = SOME GraphPort.CompassN, angleDeg = NONE, radiusPt = 24.0, spreadDeg = 42.0}},
    routeSelfLoop {edge = 1, node = nLoop, portPos = NONE, portId = NONE, slotIndex = 1, slotCount = 3, loopOpts = {compass = SOME GraphPort.CompassE, angleDeg = NONE, radiusPt = 24.0, spreadDeg = 42.0}},
    routeSelfLoop {edge = 2, node = nLoop, portPos = NONE, portId = NONE, slotIndex = 2, slotCount = 3, loopOpts = {compass = SOME GraphPort.CompassW, angleDeg = NONE, radiusPt = 24.0, spreadDeg = 42.0}}
  ]
  val eSty = {widthPt = 1.3, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
  val nSty = {widthPt = 1.1, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
  val fanEs = Vector.foldr (fn (eg : GraphGeom.edge_geom, acc) =>
    Draw.Stroke {contours = [#segments eg], style = eSty, paint = Draw.Solid (Color.fromRgb8 (45, 110, 175))} :: acc) [] (#edges fanLay)
  val loopEs = List.map (fn (eg : GraphGeom.edge_geom) =>
    Draw.Stroke {contours = [#segments eg], style = eSty, paint = Draw.Solid (Color.fromRgb8 (175, 75, 55))}) loops
  val nodesN = List.map (fn (ng : GraphGeom.node_geom) =>
    GraphShape.render {
      shape = #shape ng, box = #box ng,
      fill = SOME (Draw.Solid (Color.fromRgb8 (236, 243, 252))),
      stroke = SOME (Draw.Solid (Color.fromRgb8 (45, 85, 145))),
      strokeStyle = nSty
    }) [n0, n1, nLoop]
  fun hdr (x, y, s) =
    let val p = FontLayout.layoutParagraph {
          book = book, typeface = FontBook.latinModernPair, sizePt = 8.8, maxWidthPt = NONE,
          lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
          wrap = FontLayout.NoWrap, align = FontLayout.AlignLeft, tabularNums = true
        } s
    in Draw.Paragraph {origin = Geom2d.pt (x, y), paragraph = p, paint = Draw.Solid Color.black} end
in
  {
    widthPt = 376.0,
    heightPt = 148.0,
    background = SOME Color.white,
    root = Draw.Group ([hdr (22.0, 10.0, "Parallel Multi-Edge Fan"), hdr (236.0, 10.0, "Multi-Slot Self-Loops")] @ fanEs @ loopEs @ nodesN)
  }
end
```

</details>

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-self_loop_options.compass"></a>`compass` | `GraphPort.compass option` |  |
| <a name="fld-self_loop_options.angledeg"></a>`angleDeg` | `real option` |  |
| <a name="fld-self_loop_options.radiuspt"></a>`radiusPt` | `real` |  |
| <a name="fld-self_loop_options.spreaddeg"></a>`spreadDeg` | `real` |  |

### <a name="type-options"></a>`options`

```sml
type options = {
  mode : mode,
  curved : curved_options,
  edgeCurve : Graph.edge_id -> curved_options option,
  selfLoop : self_loop_options,
  edgeSelfLoop : Graph.edge_id -> self_loop_options option,
  fanSpacingPt : real,
  obstaclePaddingPt : real,
  portStubPt : real,
  bendPenaltyPt : real,
  crossingPenaltyPt : real,
  splineTension : real,
  clipEndpoints : bool,
  edgePorts : Graph.edge_id -> (GraphPort.port_id option * GraphPort.port_id option) option,
  limits : GraphVizLimits.limits
}
```

Complete configuration record for [`GraphRoute`](../str/GraphRoute.md) edge routing.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.mode"></a>`mode` | `mode` |  |
| <a name="fld-options.curved"></a>`curved` | `curved_options` |  |
| <a name="fld-options.edgecurve"></a>`edgeCurve` | `Graph.edge_id -> curved_options option` |  |
| <a name="fld-options.selfloop"></a>`selfLoop` | `self_loop_options` |  |
| <a name="fld-options.edgeselfloop"></a>`edgeSelfLoop` | `Graph.edge_id -> self_loop_options option` |  |
| <a name="fld-options.fanspacingpt"></a>`fanSpacingPt` | `real` |  |
| <a name="fld-options.obstaclepaddingpt"></a>`obstaclePaddingPt` | `real` |  |
| <a name="fld-options.portstubpt"></a>`portStubPt` | `real` |  |
| <a name="fld-options.bendpenaltypt"></a>`bendPenaltyPt` | `real` |  |
| <a name="fld-options.crossingpenaltypt"></a>`crossingPenaltyPt` | `real` |  |
| <a name="fld-options.splinetension"></a>`splineTension` | `real` |  |
| <a name="fld-options.clipendpoints"></a>`clipEndpoints` | `bool` |  |
| <a name="fld-options.edgeports"></a>`edgePorts` | `Graph.edge_id -> (GraphPort.port_id option * GraphPort.port_id option) option` |  |
| <a name="fld-options.limits"></a>`limits` | `GraphVizLimits.limits` |  |

### <a name="type-holten_options"></a>`holten_options`

```sml
type holten_options = {
  beta : real,
  samples : int,
  clusterCenterOverride : (GraphHierarchy.cluster_id * Geom2d.point) list
}
```

Holten (2006) hierarchical edge bundling parameters over [`GraphHierarchy.t`](../../graph/sig/GRAPH_HIERARCHY.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-holten_options.beta"></a>`beta` | `real` |  |
| <a name="fld-holten_options.samples"></a>`samples` | `int` |  |
| <a name="fld-holten_options.clustercenteroverride"></a>`clusterCenterOverride` | `(GraphHierarchy.cluster_id * Geom2d.point) list` |  |

### <a name="type-fdeb_options"></a>`fdeb_options`

```sml
type fdeb_options = {
  cycles : int,
  initialSteps : int,
  stepSize : real,
  compatibilityThreshold : real,
  springConstant : real,
  initialSubdivisions : int
}
```

FDEB (Holten &amp; van Wijk 2009) force-directed edge bundling parameters.

![Unbundled bipartite straight edges compared against FDEB force-directed edge bundling (bundleForceDirected).](../fig/GRAPH_ROUTE-type-fdeb_options.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val g = Graph.fromEdges Graph.Undirected {
    nodes = [0, 1, 2, 3, 4, 5, 6, 7],
    edges = [(0, 4, ()), (0, 5, ()), (1, 4, ()), (1, 5, ()), (1, 6, ()), (2, 5, ()), (2, 6, ()), (2, 7, ()), (3, 6, ()), (3, 7, ())]
  }
  fun mkN (id, cx, cy) : GraphGeom.node_geom = {
    node = id,
    box = {minX = cx - 7.0, minY = cy - 7.0, maxX = cx + 7.0, maxY = cy + 7.0},
    center = Geom2d.pt (cx, cy),
    shape = GraphShape.Circle
  }
  fun mkBase xOff = GraphGeom.makeLayout {
    nodes = Vector.fromList [
      mkN (0, xOff + 16.0, 38.0), mkN (1, xOff + 16.0, 70.0), mkN (2, xOff + 16.0, 102.0), mkN (3, xOff + 16.0, 134.0),
      mkN (4, xOff + 156.0, 38.0), mkN (5, xOff + 156.0, 70.0), mkN (6, xOff + 156.0, 102.0), mkN (7, xOff + 156.0, 134.0)
    ],
    ports = Vector.fromList [], clusters = Vector.fromList [],
    edges = Vector.fromList [], labels = Vector.fromList []
  }
  val lStraight = routeEdges (withMode RouteStraight defaultOptions) (g, mkBase 14.0)
  val lFdeb = bundleForceDirected defaultFdeb (g, mkBase 210.0)
  fun drawLay (title, xTitle, lay : GraphGeom.layout, col) =
    let
      val eSty = {widthPt = 1.1, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
      val es = Vector.foldr (fn (eg : GraphGeom.edge_geom, acc) =>
        Draw.Stroke {contours = [#segments eg], style = eSty, paint = Draw.Solid (Color.withAlpha 0.68 col)} :: acc) [] (#edges lay)
      val ns = Vector.foldr (fn (ng : GraphGeom.node_geom, acc) =>
        GraphShape.render {
          shape = GraphShape.Circle, box = #box ng,
          fill = SOME (Draw.Solid Color.white), stroke = SOME (Draw.Solid (Color.fromRgb8 (45, 85, 145))), strokeStyle = eSty
        } :: acc) [] (#nodes lay)
      val p = FontLayout.layoutParagraph {
        book = book, typeface = FontBook.latinModernPair, sizePt = 8.8, maxWidthPt = NONE,
        lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
        wrap = FontLayout.NoWrap, align = FontLayout.AlignCenter, tabularNums = true
      } title
      val lbl = Draw.Paragraph {origin = Geom2d.pt (xTitle - 0.5 * #widthPt p, 8.0), paragraph = p, paint = Draw.Solid Color.black}
    in
      Draw.Group (lbl :: (es @ ns))
    end
in
  {
    widthPt = 396.0,
    heightPt = 156.0,
    background = SOME Color.white,
    root = Draw.Group [
      drawLay ("Unbundled Straight Chords", 100.0, lStraight, Color.fromRgb8 (125, 138, 158)),
      drawLay ("FDEB Force-Directed Bundling", 296.0, lFdeb, Color.fromRgb8 (155, 65, 125))
    ]
  }
end
```

</details>

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fdeb_options.cycles"></a>`cycles` | `int` |  |
| <a name="fld-fdeb_options.initialsteps"></a>`initialSteps` | `int` |  |
| <a name="fld-fdeb_options.stepsize"></a>`stepSize` | `real` |  |
| <a name="fld-fdeb_options.compatibilitythreshold"></a>`compatibilityThreshold` | `real` |  |
| <a name="fld-fdeb_options.springconstant"></a>`springConstant` | `real` |  |
| <a name="fld-fdeb_options.initialsubdivisions"></a>`initialSubdivisions` | `int` |  |

## Defaults

### <a name="val-defaultcurved"></a>`defaultCurved`

```sml
val defaultCurved : curved_options
```

Default TikZ curve parameters (`bendLeftDeg = SOME 20.0`, `looseness = 1.0`).

**Example** `Real.== (#looseness defaultCurved, 1.0)`

### <a name="val-defaultselfloop"></a>`defaultSelfLoop`

```sml
val defaultSelfLoop : self_loop_options
```

Default self-loop parameters (`CompassNE`, `radiusPt = 24.0`, `spreadDeg = 42.0`).

**Example** `Real.== (#radiusPt defaultSelfLoop, 24.0)`

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default [`GraphRoute`](../str/GraphRoute.md) options selecting [`RouteFunnelSpline`](#con-routefunnelspline) and exact boundary clipping.

**Example** `#mode defaultOptions = RouteFunnelSpline andalso #clipEndpoints defaultOptions`

### <a name="val-withmode"></a>`withMode`

```sml
val withMode : mode -> options -> options
```

`withMode m opts` returns `opts` with `#mode` set to `m`.

**Example** `#mode (withMode RouteOrthoBus defaultOptions) = RouteOrthoBus`

### <a name="val-defaultholten"></a>`defaultHolten`

```sml
val defaultHolten : holten_options
```

Default Holten hierarchical edge bundling options (`beta = 0.85`, `samples = 24`).

**Example** `Real.== (#beta defaultHolten, 0.85)`

### <a name="val-defaultfdeb"></a>`defaultFdeb`

```sml
val defaultFdeb : fdeb_options
```

Default FDEB force-directed edge bundling options (`cycles = 5`, `compatibilityThreshold = 0.6`).

**Example** `#cycles defaultFdeb = 5`

## Edge routing entry points

### <a name="val-routeedges"></a>`routeEdges`

```sml
val routeEdges : options -> ('n, 'e) Graph.t * GraphGeom.layout -> GraphGeom.layout
```

`routeEdges opts (g, lay)` routes all edges of `g` against the node, port, and cluster geometry in `lay`.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) on invalid options or exceeded limits.

**Example** `let val g = Graph.fromEdges Graph.Directed {nodes = [0, 1], edges = [(0, 1, ())]} val lay0 = GraphGeom.makeLayout {nodes = Vector.fromList [{node = 0, box = {minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 20.0}, center = Geom2d.pt (10.0, 10.0), shape = GraphShape.Box}, {node = 1, box = {minX = 60.0, minY = 0.0, maxX = 80.0, maxY = 20.0}, center = Geom2d.pt (70.0, 10.0), shape = GraphShape.Box}], ports = Vector.fromList [], clusters = Vector.fromList [], edges = Vector.fromList [], labels = Vector.fromList []} val lay = routeEdges (withMode RouteStraight defaultOptions) (g, lay0) in Vector.length (#edges lay) = 1 end`

### <a name="val-routeedgelist"></a>`routeEdgeList`

```sml
val routeEdgeList : options -> ('n, 'e) Graph.t * GraphGeom.layout -> GraphGeom.edge_geom vector
```

`routeEdgeList opts (g, lay)` computes routed [`GraphGeom.edge_geom`](../sig/GRAPH_GEOM.md#type-edge_geom) records for all edges of `g`.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) on invalid options or exceeded limits.

**Example** `let val g = Graph.fromEdges Graph.Directed {nodes = [0], edges = [(0, 0, ())]} val lay0 = GraphGeom.makeLayout {nodes = Vector.fromList [{node = 0, box = {minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 20.0}, center = Geom2d.pt (10.0, 10.0), shape = GraphShape.Circle}], ports = Vector.fromList [], clusters = Vector.fromList [], edges = Vector.fromList [], labels = Vector.fromList []} val es = routeEdgeList defaultOptions (g, lay0) in Vector.length es = 1 andalso not (List.null (#segments (Vector.sub (es, 0)))) end`

### <a name="val-routeselfloop"></a>`routeSelfLoop`

```sml
val routeSelfLoop : {
  edge : Graph.edge_id,
  node : GraphGeom.node_geom,
  portPos : Geom2d.point option,
  portId : GraphPort.port_id option,
  slotIndex : int,
  slotCount : int,
  loopOpts : self_loop_options
} -> GraphGeom.edge_geom
```

`routeSelfLoop cfg` creates a smooth self-loop `edge_geom` anchored on the node boundary or port.

**Example** `let val ng : GraphGeom.node_geom = {node = 0, box = {minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 20.0}, center = Geom2d.pt (10.0, 10.0), shape = GraphShape.Box} val eg = routeSelfLoop {edge = 0, node = ng, portPos = NONE, portId = NONE, slotIndex = 0, slotCount = 1, loopOpts = defaultSelfLoop} in List.length (#segments eg) >= 2 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-routeselfloop.edge"></a>`edge` | `Graph.edge_id` |  |
| <a name="fld-routeselfloop.node"></a>`node` | `GraphGeom.node_geom` |  |
| <a name="fld-routeselfloop.portpos"></a>`portPos` | `Geom2d.point option` |  |
| <a name="fld-routeselfloop.portid"></a>`portId` | `GraphPort.port_id option` |  |
| <a name="fld-routeselfloop.slotindex"></a>`slotIndex` | `int` |  |
| <a name="fld-routeselfloop.slotcount"></a>`slotCount` | `int` |  |
| <a name="fld-routeselfloop.loopopts"></a>`loopOpts` | `self_loop_options` |  |

### <a name="val-clipedgeendpoints"></a>`clipEdgeEndpoints`

```sml
val clipEdgeEndpoints : {
  src : GraphGeom.node_geom,
  dst : GraphGeom.node_geom,
  srcPort : Geom2d.point option,
  dstPort : Geom2d.point option,
  segments : Geom2d.segment list
} -> Geom2d.segment list
```

`clipEdgeEndpoints {src, dst, srcPort, dstPort, segments}` clips the first and last segment endpoints to `src` and `dst` boundaries.

**Example** `let val s = {node = 0, box = {minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 20.0}, center = Geom2d.pt (10.0, 10.0), shape = GraphShape.Box} val d = {node = 1, box = {minX = 40.0, minY = 0.0, maxX = 60.0, maxY = 20.0}, center = Geom2d.pt (50.0, 10.0), shape = GraphShape.Box} val segs = clipEdgeEndpoints {src = s, dst = d, srcPort = NONE, dstPort = NONE, segments = [Geom2d.SegLine (Geom2d.pt (10.0, 10.0), Geom2d.pt (50.0, 10.0))]} in Real.abs (#x (Geom2d.segmentStart (List.hd segs)) - 20.0) < 1.0e~9 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-clipedgeendpoints.src"></a>`src` | `GraphGeom.node_geom` |  |
| <a name="fld-clipedgeendpoints.dst"></a>`dst` | `GraphGeom.node_geom` |  |
| <a name="fld-clipedgeendpoints.srcport"></a>`srcPort` | `Geom2d.point option` |  |
| <a name="fld-clipedgeendpoints.dstport"></a>`dstPort` | `Geom2d.point option` |  |
| <a name="fld-clipedgeendpoints.segments"></a>`segments` | `Geom2d.segment list` |  |

## Edge bundling

### <a name="val-bundlehierarchical"></a>`bundleHierarchical`

```sml
val bundleHierarchical : holten_options -> ('n, 'e) Graph.t * GraphHierarchy.t * GraphGeom.layout -> GraphGeom.layout
```

`bundleHierarchical opts (g, h, lay)` routes edges using Holten hierarchical edge bundling over `h`.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) on invalid options (`beta` outside `[0, 1]`, `samples < 2`) or exceeded limits.

**Example** `let val g = Graph.fromEdges Graph.Directed {nodes = [0, 1], edges = [(0, 1, ())]} val h = GraphHierarchy.flat 2 val lay0 = GraphGeom.makeLayout {nodes = Vector.fromList [{node = 0, box = {minX = 0.0, minY = 0.0, maxX = 10.0, maxY = 10.0}, center = Geom2d.pt (5.0, 5.0), shape = GraphShape.Circle}, {node = 1, box = {minX = 40.0, minY = 0.0, maxX = 50.0, maxY = 10.0}, center = Geom2d.pt (45.0, 5.0), shape = GraphShape.Circle}], ports = Vector.fromList [], clusters = Vector.fromList [], edges = Vector.fromList [], labels = Vector.fromList []} val lay = bundleHierarchical defaultHolten (g, h, lay0) in Vector.length (#edges lay) = 1 end`

### <a name="val-bundleforcedirected"></a>`bundleForceDirected`

```sml
val bundleForceDirected : fdeb_options -> ('n, 'e) Graph.t * GraphGeom.layout -> GraphGeom.layout
```

`bundleForceDirected opts (g, lay)` routes edges using FDEB force-directed edge bundling over `lay`.

**Raises** [`GraphError.GraphError`](../../graph/sig/GRAPH_ERROR.md#exn-grapherror) on invalid options or exceeded limits.

**Example** `let val g = Graph.fromEdges Graph.Undirected {nodes = [0, 1, 2, 3], edges = [(0, 1, ()), (2, 3, ())]} val lay0 = GraphGeom.makeLayout {nodes = Vector.fromList [{node = 0, box = {minX = 0.0, minY = 0.0, maxX = 10.0, maxY = 10.0}, center = Geom2d.pt (5.0, 5.0), shape = GraphShape.Circle}, {node = 1, box = {minX = 80.0, minY = 0.0, maxX = 90.0, maxY = 10.0}, center = Geom2d.pt (85.0, 5.0), shape = GraphShape.Circle}, {node = 2, box = {minX = 0.0, minY = 16.0, maxX = 10.0, maxY = 26.0}, center = Geom2d.pt (5.0, 21.0), shape = GraphShape.Circle}, {node = 3, box = {minX = 80.0, minY = 16.0, maxX = 90.0, maxY = 26.0}, center = Geom2d.pt (85.0, 21.0), shape = GraphShape.Circle}], ports = Vector.fromList [], clusters = Vector.fromList [], edges = Vector.fromList [], labels = Vector.fromList []} val lay = bundleForceDirected defaultFdeb (g, lay0) in Vector.length (#edges lay) = 2 end`

---

<sub>Generated by runedoc from lib/graphviz/graph\_route\_sig.sml; do not edit.</sub>
