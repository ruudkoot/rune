(* Tier-1 fluent graph visualization builder over Graph.t, TikZ-inspired
   topology combinators, cluster collapse, warm-start/pinned layout hooks,
   interactive compile/hitTestGraph/regionQuery, and VizFigure.panel bridge (M19).

   Implements: GRAPH_VIZ *)
structure GraphViz :> GRAPH_VIZ =
struct
  structure G = Geom2d
  structure P = DrawPath

  datatype layout_engine =
      LayoutAuto
    | LayoutLayered of GraphLayered.options
    | LayoutOrtho of GraphOrtho.options
    | LayoutForce of GraphForce.options
    | LayoutTree of GraphTree.options
    | LayoutCircular of GraphCircular.options
    | LayoutHierarchy of GraphHierarchyLayout.options
    | LayoutRelational of GraphRelational.options
    | LayoutFixed of GraphGeom.layout

  datatype legend_pos = datatype VizText.legend_pos

  datatype 'n tikz_tree =
      Leaf of 'n
    | Branch of 'n * 'n tikz_tree list

  datatype hit_target =
      HitNode of Graph.node_id
    | HitEdge of Graph.edge_id
    | HitPort of {node : Graph.node_id, port : GraphPort.port_id}
    | HitCluster of GraphHierarchy.cluster_id
    | HitNodeLabel of Graph.node_id
    | HitEdgeLabel of Graph.edge_id
    | HitLegendItem of string

  type graph_view = {
    screenRectPt : G.box,
    worldBox : G.box,
    worldToScreen : G.point -> G.point,
    screenToWorld : G.point -> G.point
  }

  type compiled_graph = {
    scene : Draw.scene,
    layout : GraphGeom.layout,
    metrics : LayoutMetrics.t,
    view : graph_view,
    hits : (int * hit_target) vector,
    spatialIndex : Geom2dSpatial.rtree
  }

  type ('n, 'e) diagram = {
    graph : ('n, 'e) Graph.t,
    layoutEngine : layout_engine,
    routing : GraphRoute.options option,
    bundling : GraphRoute.holten_options option,
    overlap : GraphOverlap.options option,
    labels : GraphLabel.options option,
    theme : GraphTheme.t,
    title : string,
    subtitle : string,
    legendEntries : VizLegend.entry list,
    colorbar : VizLegend.colorbar_spec option,
    sizeLegend : VizLegend.size_legend_spec option,
    legendPos : legend_pos,
    sizePt : (real * real) option,
    limits : GraphVizLimits.limits,
    nodePorts : (Graph.node_id -> GraphLayered.node_port_config option) option,
    edgePorts : (Graph.edge_id -> GraphLayered.edge_port_config option) option,
    hierarchy : GraphHierarchy.t option,
    swimlaneOrient : GraphLayered.swimlane_orientation,
    swimlanes : GraphLayered.swimlane_spec list,
    rankConstraints : GraphLayered.rank_constraint list,
    forceConstraints : GraphForce.constraint list,
    collapsedClusters : GraphHierarchy.cluster_id list,
    warmStart : GraphGeom.layout option,
    pinned : (Graph.node_id * G.point) list,
    nodeShape : (Graph.node_id * 'n -> GraphShape.t) option,
    nodeSize : (Graph.node_id * 'n -> G.size) option,
    nodeFill : (Graph.node_id * 'n -> Color.t) option,
    nodeStroke : (Graph.node_id * 'n -> Color.t) option,
    nodeLabel : (Graph.node_id * 'n -> string option) option,
    nodeLabelMode : (Graph.node_id * 'n -> GraphLabel.node_label_mode) option,
    edgeColor : (Graph.edge_id * 'e -> Color.t) option,
    edgeWidth : (Graph.edge_id * 'e -> real) option,
    edgeDash : (Graph.edge_id * 'e -> real list) option,
    edgeLabel : (Graph.edge_id * 'e -> string option) option,
    edgeLabelPos : (Graph.edge_id * 'e -> GraphLabel.edge_label_pos) option,
    arrowHead : (Graph.edge_id * 'e -> DrawArrow.spec) option,
    arrowTail : (Graph.edge_id * 'e -> DrawArrow.spec) option,
    clusterLabel : (GraphHierarchy.cluster_id -> string option) option,
    clusterFill : (GraphHierarchy.cluster_id -> Color.t) option
  }

  fun raiseInvalid (msg : string) : 'a =
    raise GraphError.GraphError {code = GraphError.InvalidArgument, message = msg}

  fun diagram (g : ('n, 'e) Graph.t) : ('n, 'e) diagram = {
    graph = g,
    layoutEngine = LayoutAuto,
    routing = NONE,
    bundling = NONE,
    overlap = NONE,
    labels = NONE,
    theme = GraphTheme.publication,
    title = "",
    subtitle = "",
    legendEntries = [],
    colorbar = NONE,
    sizeLegend = NONE,
    legendPos = LegendAuto,
    sizePt = NONE,
    limits = GraphVizLimits.defaultLimits,
    nodePorts = NONE,
    edgePorts = NONE,
    hierarchy = NONE,
    swimlaneOrient = GraphLayered.LaneNone,
    swimlanes = [],
    rankConstraints = [],
    forceConstraints = [],
    collapsedClusters = [],
    warmStart = NONE,
    pinned = [],
    nodeShape = NONE,
    nodeSize = NONE,
    nodeFill = NONE,
    nodeStroke = NONE,
    nodeLabel = NONE,
    nodeLabelMode = NONE,
    edgeColor = NONE,
    edgeWidth = NONE,
    edgeDash = NONE,
    edgeLabel = NONE,
    edgeLabelPos = NONE,
    arrowHead = NONE,
    arrowTail = NONE,
    clusterLabel = NONE,
    clusterFill = NONE
  }

  fun fromEdges dir spec = diagram (Graph.fromEdges dir spec)

  fun update (d : ('n, 'e) diagram) (f : {
        graph : ('n, 'e) Graph.t,
        layoutEngine : layout_engine,
        routing : GraphRoute.options option,
        bundling : GraphRoute.holten_options option,
        overlap : GraphOverlap.options option,
        labels : GraphLabel.options option,
        theme : GraphTheme.t,
        title : string,
        subtitle : string,
        legendEntries : VizLegend.entry list,
        colorbar : VizLegend.colorbar_spec option,
        sizeLegend : VizLegend.size_legend_spec option,
        legendPos : legend_pos,
        sizePt : (real * real) option,
        limits : GraphVizLimits.limits,
        nodePorts : (Graph.node_id -> GraphLayered.node_port_config option) option,
        edgePorts : (Graph.edge_id -> GraphLayered.edge_port_config option) option,
        hierarchy : GraphHierarchy.t option,
        swimlaneOrient : GraphLayered.swimlane_orientation,
        swimlanes : GraphLayered.swimlane_spec list,
        rankConstraints : GraphLayered.rank_constraint list,
        forceConstraints : GraphForce.constraint list,
        collapsedClusters : GraphHierarchy.cluster_id list,
        warmStart : GraphGeom.layout option,
        pinned : (Graph.node_id * G.point) list,
        nodeShape : (Graph.node_id * 'n -> GraphShape.t) option,
        nodeSize : (Graph.node_id * 'n -> G.size) option,
        nodeFill : (Graph.node_id * 'n -> Color.t) option,
        nodeStroke : (Graph.node_id * 'n -> Color.t) option,
        nodeLabel : (Graph.node_id * 'n -> string option) option,
        nodeLabelMode : (Graph.node_id * 'n -> GraphLabel.node_label_mode) option,
        edgeColor : (Graph.edge_id * 'e -> Color.t) option,
        edgeWidth : (Graph.edge_id * 'e -> real) option,
        edgeDash : (Graph.edge_id * 'e -> real list) option,
        edgeLabel : (Graph.edge_id * 'e -> string option) option,
        edgeLabelPos : (Graph.edge_id * 'e -> GraphLabel.edge_label_pos) option,
        arrowHead : (Graph.edge_id * 'e -> DrawArrow.spec) option,
        arrowTail : (Graph.edge_id * 'e -> DrawArrow.spec) option,
        clusterLabel : (GraphHierarchy.cluster_id -> string option) option,
        clusterFill : (GraphHierarchy.cluster_id -> Color.t) option
      } -> ('n, 'e) diagram) : ('n, 'e) diagram = f d

  fun withLayout eng (d : ('n, 'e) diagram) : ('n, 'e) diagram = {
    graph = #graph d, layoutEngine = eng, routing = #routing d, bundling = #bundling d,
    overlap = #overlap d, labels = #labels d, theme = #theme d, title = #title d,
    subtitle = #subtitle d, legendEntries = #legendEntries d, colorbar = #colorbar d,
    sizeLegend = #sizeLegend d, legendPos = #legendPos d, sizePt = #sizePt d,
    limits = #limits d, nodePorts = #nodePorts d, edgePorts = #edgePorts d,
    hierarchy = #hierarchy d, swimlaneOrient = #swimlaneOrient d, swimlanes = #swimlanes d,
    rankConstraints = #rankConstraints d, forceConstraints = #forceConstraints d,
    collapsedClusters = #collapsedClusters d, warmStart = #warmStart d, pinned = #pinned d,
    nodeShape = #nodeShape d, nodeSize = #nodeSize d, nodeFill = #nodeFill d,
    nodeStroke = #nodeStroke d, nodeLabel = #nodeLabel d, nodeLabelMode = #nodeLabelMode d,
    edgeColor = #edgeColor d, edgeWidth = #edgeWidth d, edgeDash = #edgeDash d,
    edgeLabel = #edgeLabel d, edgeLabelPos = #edgeLabelPos d, arrowHead = #arrowHead d,
    arrowTail = #arrowTail d, clusterLabel = #clusterLabel d, clusterFill = #clusterFill d
  }

  fun withRouting r (d : ('n, 'e) diagram) : ('n, 'e) diagram = {
    graph = #graph d, layoutEngine = #layoutEngine d, routing = SOME r, bundling = #bundling d,
    overlap = #overlap d, labels = #labels d, theme = #theme d, title = #title d,
    subtitle = #subtitle d, legendEntries = #legendEntries d, colorbar = #colorbar d,
    sizeLegend = #sizeLegend d, legendPos = #legendPos d, sizePt = #sizePt d,
    limits = #limits d, nodePorts = #nodePorts d, edgePorts = #edgePorts d,
    hierarchy = #hierarchy d, swimlaneOrient = #swimlaneOrient d, swimlanes = #swimlanes d,
    rankConstraints = #rankConstraints d, forceConstraints = #forceConstraints d,
    collapsedClusters = #collapsedClusters d, warmStart = #warmStart d, pinned = #pinned d,
    nodeShape = #nodeShape d, nodeSize = #nodeSize d, nodeFill = #nodeFill d,
    nodeStroke = #nodeStroke d, nodeLabel = #nodeLabel d, nodeLabelMode = #nodeLabelMode d,
    edgeColor = #edgeColor d, edgeWidth = #edgeWidth d, edgeDash = #edgeDash d,
    edgeLabel = #edgeLabel d, edgeLabelPos = #edgeLabelPos d, arrowHead = #arrowHead d,
    arrowTail = #arrowTail d, clusterLabel = #clusterLabel d, clusterFill = #clusterFill d
  }

  fun withBundling b (d : ('n, 'e) diagram) : ('n, 'e) diagram = {
    graph = #graph d, layoutEngine = #layoutEngine d, routing = #routing d, bundling = SOME b,
    overlap = #overlap d, labels = #labels d, theme = #theme d, title = #title d,
    subtitle = #subtitle d, legendEntries = #legendEntries d, colorbar = #colorbar d,
    sizeLegend = #sizeLegend d, legendPos = #legendPos d, sizePt = #sizePt d,
    limits = #limits d, nodePorts = #nodePorts d, edgePorts = #edgePorts d,
    hierarchy = #hierarchy d, swimlaneOrient = #swimlaneOrient d, swimlanes = #swimlanes d,
    rankConstraints = #rankConstraints d, forceConstraints = #forceConstraints d,
    collapsedClusters = #collapsedClusters d, warmStart = #warmStart d, pinned = #pinned d,
    nodeShape = #nodeShape d, nodeSize = #nodeSize d, nodeFill = #nodeFill d,
    nodeStroke = #nodeStroke d, nodeLabel = #nodeLabel d, nodeLabelMode = #nodeLabelMode d,
    edgeColor = #edgeColor d, edgeWidth = #edgeWidth d, edgeDash = #edgeDash d,
    edgeLabel = #edgeLabel d, edgeLabelPos = #edgeLabelPos d, arrowHead = #arrowHead d,
    arrowTail = #arrowTail d, clusterLabel = #clusterLabel d, clusterFill = #clusterFill d
  }

  fun withOverlap ov (d : ('n, 'e) diagram) : ('n, 'e) diagram = {
    graph = #graph d, layoutEngine = #layoutEngine d, routing = #routing d, bundling = #bundling d,
    overlap = SOME ov, labels = #labels d, theme = #theme d, title = #title d,
    subtitle = #subtitle d, legendEntries = #legendEntries d, colorbar = #colorbar d,
    sizeLegend = #sizeLegend d, legendPos = #legendPos d, sizePt = #sizePt d,
    limits = #limits d, nodePorts = #nodePorts d, edgePorts = #edgePorts d,
    hierarchy = #hierarchy d, swimlaneOrient = #swimlaneOrient d, swimlanes = #swimlanes d,
    rankConstraints = #rankConstraints d, forceConstraints = #forceConstraints d,
    collapsedClusters = #collapsedClusters d, warmStart = #warmStart d, pinned = #pinned d,
    nodeShape = #nodeShape d, nodeSize = #nodeSize d, nodeFill = #nodeFill d,
    nodeStroke = #nodeStroke d, nodeLabel = #nodeLabel d, nodeLabelMode = #nodeLabelMode d,
    edgeColor = #edgeColor d, edgeWidth = #edgeWidth d, edgeDash = #edgeDash d,
    edgeLabel = #edgeLabel d, edgeLabelPos = #edgeLabelPos d, arrowHead = #arrowHead d,
    arrowTail = #arrowTail d, clusterLabel = #clusterLabel d, clusterFill = #clusterFill d
  }

  fun withLabels lbls (d : ('n, 'e) diagram) : ('n, 'e) diagram = {
    graph = #graph d, layoutEngine = #layoutEngine d, routing = #routing d, bundling = #bundling d,
    overlap = #overlap d, labels = SOME lbls, theme = #theme d, title = #title d,
    subtitle = #subtitle d, legendEntries = #legendEntries d, colorbar = #colorbar d,
    sizeLegend = #sizeLegend d, legendPos = #legendPos d, sizePt = #sizePt d,
    limits = #limits d, nodePorts = #nodePorts d, edgePorts = #edgePorts d,
    hierarchy = #hierarchy d, swimlaneOrient = #swimlaneOrient d, swimlanes = #swimlanes d,
    rankConstraints = #rankConstraints d, forceConstraints = #forceConstraints d,
    collapsedClusters = #collapsedClusters d, warmStart = #warmStart d, pinned = #pinned d,
    nodeShape = #nodeShape d, nodeSize = #nodeSize d, nodeFill = #nodeFill d,
    nodeStroke = #nodeStroke d, nodeLabel = #nodeLabel d, nodeLabelMode = #nodeLabelMode d,
    edgeColor = #edgeColor d, edgeWidth = #edgeWidth d, edgeDash = #edgeDash d,
    edgeLabel = #edgeLabel d, edgeLabelPos = #edgeLabelPos d, arrowHead = #arrowHead d,
    arrowTail = #arrowTail d, clusterLabel = #clusterLabel d, clusterFill = #clusterFill d
  }

  fun withTheme th (d : ('n, 'e) diagram) : ('n, 'e) diagram = {
    graph = #graph d, layoutEngine = #layoutEngine d, routing = #routing d, bundling = #bundling d,
    overlap = #overlap d, labels = #labels d, theme = th, title = #title d,
    subtitle = #subtitle d, legendEntries = #legendEntries d, colorbar = #colorbar d,
    sizeLegend = #sizeLegend d, legendPos = #legendPos d, sizePt = #sizePt d,
    limits = #limits d, nodePorts = #nodePorts d, edgePorts = #edgePorts d,
    hierarchy = #hierarchy d, swimlaneOrient = #swimlaneOrient d, swimlanes = #swimlanes d,
    rankConstraints = #rankConstraints d, forceConstraints = #forceConstraints d,
    collapsedClusters = #collapsedClusters d, warmStart = #warmStart d, pinned = #pinned d,
    nodeShape = #nodeShape d, nodeSize = #nodeSize d, nodeFill = #nodeFill d,
    nodeStroke = #nodeStroke d, nodeLabel = #nodeLabel d, nodeLabelMode = #nodeLabelMode d,
    edgeColor = #edgeColor d, edgeWidth = #edgeWidth d, edgeDash = #edgeDash d,
    edgeLabel = #edgeLabel d, edgeLabelPos = #edgeLabelPos d, arrowHead = #arrowHead d,
    arrowTail = #arrowTail d, clusterLabel = #clusterLabel d, clusterFill = #clusterFill d
  }

  fun withTitle t (d : ('n, 'e) diagram) : ('n, 'e) diagram = {
    graph = #graph d, layoutEngine = #layoutEngine d, routing = #routing d, bundling = #bundling d,
    overlap = #overlap d, labels = #labels d, theme = #theme d, title = t,
    subtitle = #subtitle d, legendEntries = #legendEntries d, colorbar = #colorbar d,
    sizeLegend = #sizeLegend d, legendPos = #legendPos d, sizePt = #sizePt d,
    limits = #limits d, nodePorts = #nodePorts d, edgePorts = #edgePorts d,
    hierarchy = #hierarchy d, swimlaneOrient = #swimlaneOrient d, swimlanes = #swimlanes d,
    rankConstraints = #rankConstraints d, forceConstraints = #forceConstraints d,
    collapsedClusters = #collapsedClusters d, warmStart = #warmStart d, pinned = #pinned d,
    nodeShape = #nodeShape d, nodeSize = #nodeSize d, nodeFill = #nodeFill d,
    nodeStroke = #nodeStroke d, nodeLabel = #nodeLabel d, nodeLabelMode = #nodeLabelMode d,
    edgeColor = #edgeColor d, edgeWidth = #edgeWidth d, edgeDash = #edgeDash d,
    edgeLabel = #edgeLabel d, edgeLabelPos = #edgeLabelPos d, arrowHead = #arrowHead d,
    arrowTail = #arrowTail d, clusterLabel = #clusterLabel d, clusterFill = #clusterFill d
  }

  fun withSubtitle s (d : ('n, 'e) diagram) : ('n, 'e) diagram = {
    graph = #graph d, layoutEngine = #layoutEngine d, routing = #routing d, bundling = #bundling d,
    overlap = #overlap d, labels = #labels d, theme = #theme d, title = #title d,
    subtitle = s, legendEntries = #legendEntries d, colorbar = #colorbar d,
    sizeLegend = #sizeLegend d, legendPos = #legendPos d, sizePt = #sizePt d,
    limits = #limits d, nodePorts = #nodePorts d, edgePorts = #edgePorts d,
    hierarchy = #hierarchy d, swimlaneOrient = #swimlaneOrient d, swimlanes = #swimlanes d,
    rankConstraints = #rankConstraints d, forceConstraints = #forceConstraints d,
    collapsedClusters = #collapsedClusters d, warmStart = #warmStart d, pinned = #pinned d,
    nodeShape = #nodeShape d, nodeSize = #nodeSize d, nodeFill = #nodeFill d,
    nodeStroke = #nodeStroke d, nodeLabel = #nodeLabel d, nodeLabelMode = #nodeLabelMode d,
    edgeColor = #edgeColor d, edgeWidth = #edgeWidth d, edgeDash = #edgeDash d,
    edgeLabel = #edgeLabel d, edgeLabelPos = #edgeLabelPos d, arrowHead = #arrowHead d,
    arrowTail = #arrowTail d, clusterLabel = #clusterLabel d, clusterFill = #clusterFill d
  }

  fun withLegend entries (d : ('n, 'e) diagram) : ('n, 'e) diagram = {
    graph = #graph d, layoutEngine = #layoutEngine d, routing = #routing d, bundling = #bundling d,
    overlap = #overlap d, labels = #labels d, theme = #theme d, title = #title d,
    subtitle = #subtitle d, legendEntries = entries, colorbar = #colorbar d,
    sizeLegend = #sizeLegend d, legendPos = #legendPos d, sizePt = #sizePt d,
    limits = #limits d, nodePorts = #nodePorts d, edgePorts = #edgePorts d,
    hierarchy = #hierarchy d, swimlaneOrient = #swimlaneOrient d, swimlanes = #swimlanes d,
    rankConstraints = #rankConstraints d, forceConstraints = #forceConstraints d,
    collapsedClusters = #collapsedClusters d, warmStart = #warmStart d, pinned = #pinned d,
    nodeShape = #nodeShape d, nodeSize = #nodeSize d, nodeFill = #nodeFill d,
    nodeStroke = #nodeStroke d, nodeLabel = #nodeLabel d, nodeLabelMode = #nodeLabelMode d,
    edgeColor = #edgeColor d, edgeWidth = #edgeWidth d, edgeDash = #edgeDash d,
    edgeLabel = #edgeLabel d, edgeLabelPos = #edgeLabelPos d, arrowHead = #arrowHead d,
    arrowTail = #arrowTail d, clusterLabel = #clusterLabel d, clusterFill = #clusterFill d
  }

  fun withColorbar cb (d : ('n, 'e) diagram) : ('n, 'e) diagram = {
    graph = #graph d, layoutEngine = #layoutEngine d, routing = #routing d, bundling = #bundling d,
    overlap = #overlap d, labels = #labels d, theme = #theme d, title = #title d,
    subtitle = #subtitle d, legendEntries = #legendEntries d, colorbar = SOME cb,
    sizeLegend = #sizeLegend d, legendPos = #legendPos d, sizePt = #sizePt d,
    limits = #limits d, nodePorts = #nodePorts d, edgePorts = #edgePorts d,
    hierarchy = #hierarchy d, swimlaneOrient = #swimlaneOrient d, swimlanes = #swimlanes d,
    rankConstraints = #rankConstraints d, forceConstraints = #forceConstraints d,
    collapsedClusters = #collapsedClusters d, warmStart = #warmStart d, pinned = #pinned d,
    nodeShape = #nodeShape d, nodeSize = #nodeSize d, nodeFill = #nodeFill d,
    nodeStroke = #nodeStroke d, nodeLabel = #nodeLabel d, nodeLabelMode = #nodeLabelMode d,
    edgeColor = #edgeColor d, edgeWidth = #edgeWidth d, edgeDash = #edgeDash d,
    edgeLabel = #edgeLabel d, edgeLabelPos = #edgeLabelPos d, arrowHead = #arrowHead d,
    arrowTail = #arrowTail d, clusterLabel = #clusterLabel d, clusterFill = #clusterFill d
  }

  fun withSizeLegend sz (d : ('n, 'e) diagram) : ('n, 'e) diagram = {
    graph = #graph d, layoutEngine = #layoutEngine d, routing = #routing d, bundling = #bundling d,
    overlap = #overlap d, labels = #labels d, theme = #theme d, title = #title d,
    subtitle = #subtitle d, legendEntries = #legendEntries d, colorbar = #colorbar d,
    sizeLegend = SOME sz, legendPos = #legendPos d, sizePt = #sizePt d,
    limits = #limits d, nodePorts = #nodePorts d, edgePorts = #edgePorts d,
    hierarchy = #hierarchy d, swimlaneOrient = #swimlaneOrient d, swimlanes = #swimlanes d,
    rankConstraints = #rankConstraints d, forceConstraints = #forceConstraints d,
    collapsedClusters = #collapsedClusters d, warmStart = #warmStart d, pinned = #pinned d,
    nodeShape = #nodeShape d, nodeSize = #nodeSize d, nodeFill = #nodeFill d,
    nodeStroke = #nodeStroke d, nodeLabel = #nodeLabel d, nodeLabelMode = #nodeLabelMode d,
    edgeColor = #edgeColor d, edgeWidth = #edgeWidth d, edgeDash = #edgeDash d,
    edgeLabel = #edgeLabel d, edgeLabelPos = #edgeLabelPos d, arrowHead = #arrowHead d,
    arrowTail = #arrowTail d, clusterLabel = #clusterLabel d, clusterFill = #clusterFill d
  }

  fun withLegendPosition lp (d : ('n, 'e) diagram) : ('n, 'e) diagram = {
    graph = #graph d, layoutEngine = #layoutEngine d, routing = #routing d, bundling = #bundling d,
    overlap = #overlap d, labels = #labels d, theme = #theme d, title = #title d,
    subtitle = #subtitle d, legendEntries = #legendEntries d, colorbar = #colorbar d,
    sizeLegend = #sizeLegend d, legendPos = lp, sizePt = #sizePt d,
    limits = #limits d, nodePorts = #nodePorts d, edgePorts = #edgePorts d,
    hierarchy = #hierarchy d, swimlaneOrient = #swimlaneOrient d, swimlanes = #swimlanes d,
    rankConstraints = #rankConstraints d, forceConstraints = #forceConstraints d,
    collapsedClusters = #collapsedClusters d, warmStart = #warmStart d, pinned = #pinned d,
    nodeShape = #nodeShape d, nodeSize = #nodeSize d, nodeFill = #nodeFill d,
    nodeStroke = #nodeStroke d, nodeLabel = #nodeLabel d, nodeLabelMode = #nodeLabelMode d,
    edgeColor = #edgeColor d, edgeWidth = #edgeWidth d, edgeDash = #edgeDash d,
    edgeLabel = #edgeLabel d, edgeLabelPos = #edgeLabelPos d, arrowHead = #arrowHead d,
    arrowTail = #arrowTail d, clusterLabel = #clusterLabel d, clusterFill = #clusterFill d
  }

  fun withSizePt (w, h) (d : ('n, 'e) diagram) : ('n, 'e) diagram = {
    graph = #graph d, layoutEngine = #layoutEngine d, routing = #routing d, bundling = #bundling d,
    overlap = #overlap d, labels = #labels d, theme = #theme d, title = #title d,
    subtitle = #subtitle d, legendEntries = #legendEntries d, colorbar = #colorbar d,
    sizeLegend = #sizeLegend d, legendPos = #legendPos d, sizePt = SOME (w, h),
    limits = #limits d, nodePorts = #nodePorts d, edgePorts = #edgePorts d,
    hierarchy = #hierarchy d, swimlaneOrient = #swimlaneOrient d, swimlanes = #swimlanes d,
    rankConstraints = #rankConstraints d, forceConstraints = #forceConstraints d,
    collapsedClusters = #collapsedClusters d, warmStart = #warmStart d, pinned = #pinned d,
    nodeShape = #nodeShape d, nodeSize = #nodeSize d, nodeFill = #nodeFill d,
    nodeStroke = #nodeStroke d, nodeLabel = #nodeLabel d, nodeLabelMode = #nodeLabelMode d,
    edgeColor = #edgeColor d, edgeWidth = #edgeWidth d, edgeDash = #edgeDash d,
    edgeLabel = #edgeLabel d, edgeLabelPos = #edgeLabelPos d, arrowHead = #arrowHead d,
    arrowTail = #arrowTail d, clusterLabel = #clusterLabel d, clusterFill = #clusterFill d
  }

  fun withLimits lim (d : ('n, 'e) diagram) : ('n, 'e) diagram = {
    graph = #graph d, layoutEngine = #layoutEngine d, routing = #routing d, bundling = #bundling d,
    overlap = #overlap d, labels = #labels d, theme = #theme d, title = #title d,
    subtitle = #subtitle d, legendEntries = #legendEntries d, colorbar = #colorbar d,
    sizeLegend = #sizeLegend d, legendPos = #legendPos d, sizePt = #sizePt d,
    limits = lim, nodePorts = #nodePorts d, edgePorts = #edgePorts d,
    hierarchy = #hierarchy d, swimlaneOrient = #swimlaneOrient d, swimlanes = #swimlanes d,
    rankConstraints = #rankConstraints d, forceConstraints = #forceConstraints d,
    collapsedClusters = #collapsedClusters d, warmStart = #warmStart d, pinned = #pinned d,
    nodeShape = #nodeShape d, nodeSize = #nodeSize d, nodeFill = #nodeFill d,
    nodeStroke = #nodeStroke d, nodeLabel = #nodeLabel d, nodeLabelMode = #nodeLabelMode d,
    edgeColor = #edgeColor d, edgeWidth = #edgeWidth d, edgeDash = #edgeDash d,
    edgeLabel = #edgeLabel d, edgeLabelPos = #edgeLabelPos d, arrowHead = #arrowHead d,
    arrowTail = #arrowTail d, clusterLabel = #clusterLabel d, clusterFill = #clusterFill d
  }

  fun withPorts {nodePorts, edgePorts} (d : ('n, 'e) diagram) : ('n, 'e) diagram = {
    graph = #graph d, layoutEngine = #layoutEngine d, routing = #routing d, bundling = #bundling d,
    overlap = #overlap d, labels = #labels d, theme = #theme d, title = #title d,
    subtitle = #subtitle d, legendEntries = #legendEntries d, colorbar = #colorbar d,
    sizeLegend = #sizeLegend d, legendPos = #legendPos d, sizePt = #sizePt d,
    limits = #limits d, nodePorts = SOME nodePorts, edgePorts = SOME edgePorts,
    hierarchy = #hierarchy d, swimlaneOrient = #swimlaneOrient d, swimlanes = #swimlanes d,
    rankConstraints = #rankConstraints d, forceConstraints = #forceConstraints d,
    collapsedClusters = #collapsedClusters d, warmStart = #warmStart d, pinned = #pinned d,
    nodeShape = #nodeShape d, nodeSize = #nodeSize d, nodeFill = #nodeFill d,
    nodeStroke = #nodeStroke d, nodeLabel = #nodeLabel d, nodeLabelMode = #nodeLabelMode d,
    edgeColor = #edgeColor d, edgeWidth = #edgeWidth d, edgeDash = #edgeDash d,
    edgeLabel = #edgeLabel d, edgeLabelPos = #edgeLabelPos d, arrowHead = #arrowHead d,
    arrowTail = #arrowTail d, clusterLabel = #clusterLabel d, clusterFill = #clusterFill d
  }

  fun withClusters h (d : ('n, 'e) diagram) : ('n, 'e) diagram = {
    graph = #graph d, layoutEngine = #layoutEngine d, routing = #routing d, bundling = #bundling d,
    overlap = #overlap d, labels = #labels d, theme = #theme d, title = #title d,
    subtitle = #subtitle d, legendEntries = #legendEntries d, colorbar = #colorbar d,
    sizeLegend = #sizeLegend d, legendPos = #legendPos d, sizePt = #sizePt d,
    limits = #limits d, nodePorts = #nodePorts d, edgePorts = #edgePorts d,
    hierarchy = SOME h, swimlaneOrient = #swimlaneOrient d, swimlanes = #swimlanes d,
    rankConstraints = #rankConstraints d, forceConstraints = #forceConstraints d,
    collapsedClusters = #collapsedClusters d, warmStart = #warmStart d, pinned = #pinned d,
    nodeShape = #nodeShape d, nodeSize = #nodeSize d, nodeFill = #nodeFill d,
    nodeStroke = #nodeStroke d, nodeLabel = #nodeLabel d, nodeLabelMode = #nodeLabelMode d,
    edgeColor = #edgeColor d, edgeWidth = #edgeWidth d, edgeDash = #edgeDash d,
    edgeLabel = #edgeLabel d, edgeLabelPos = #edgeLabelPos d, arrowHead = #arrowHead d,
    arrowTail = #arrowTail d, clusterLabel = #clusterLabel d, clusterFill = #clusterFill d
  }

  fun withSwimlanes (orient, lanes) (d : ('n, 'e) diagram) : ('n, 'e) diagram = {
    graph = #graph d, layoutEngine = #layoutEngine d, routing = #routing d, bundling = #bundling d,
    overlap = #overlap d, labels = #labels d, theme = #theme d, title = #title d,
    subtitle = #subtitle d, legendEntries = #legendEntries d, colorbar = #colorbar d,
    sizeLegend = #sizeLegend d, legendPos = #legendPos d, sizePt = #sizePt d,
    limits = #limits d, nodePorts = #nodePorts d, edgePorts = #edgePorts d,
    hierarchy = #hierarchy d, swimlaneOrient = orient, swimlanes = lanes,
    rankConstraints = #rankConstraints d, forceConstraints = #forceConstraints d,
    collapsedClusters = #collapsedClusters d, warmStart = #warmStart d, pinned = #pinned d,
    nodeShape = #nodeShape d, nodeSize = #nodeSize d, nodeFill = #nodeFill d,
    nodeStroke = #nodeStroke d, nodeLabel = #nodeLabel d, nodeLabelMode = #nodeLabelMode d,
    edgeColor = #edgeColor d, edgeWidth = #edgeWidth d, edgeDash = #edgeDash d,
    edgeLabel = #edgeLabel d, edgeLabelPos = #edgeLabelPos d, arrowHead = #arrowHead d,
    arrowTail = #arrowTail d, clusterLabel = #clusterLabel d, clusterFill = #clusterFill d
  }

  fun withConstraints {rankConstraints, forceConstraints} (d : ('n, 'e) diagram) : ('n, 'e) diagram = {
    graph = #graph d, layoutEngine = #layoutEngine d, routing = #routing d, bundling = #bundling d,
    overlap = #overlap d, labels = #labels d, theme = #theme d, title = #title d,
    subtitle = #subtitle d, legendEntries = #legendEntries d, colorbar = #colorbar d,
    sizeLegend = #sizeLegend d, legendPos = #legendPos d, sizePt = #sizePt d,
    limits = #limits d, nodePorts = #nodePorts d, edgePorts = #edgePorts d,
    hierarchy = #hierarchy d, swimlaneOrient = #swimlaneOrient d, swimlanes = #swimlanes d,
    rankConstraints = rankConstraints, forceConstraints = forceConstraints,
    collapsedClusters = #collapsedClusters d, warmStart = #warmStart d, pinned = #pinned d,
    nodeShape = #nodeShape d, nodeSize = #nodeSize d, nodeFill = #nodeFill d,
    nodeStroke = #nodeStroke d, nodeLabel = #nodeLabel d, nodeLabelMode = #nodeLabelMode d,
    edgeColor = #edgeColor d, edgeWidth = #edgeWidth d, edgeDash = #edgeDash d,
    edgeLabel = #edgeLabel d, edgeLabelPos = #edgeLabelPos d, arrowHead = #arrowHead d,
    arrowTail = #arrowTail d, clusterLabel = #clusterLabel d, clusterFill = #clusterFill d
  }

  fun withCollapsedClusters cids (d : ('n, 'e) diagram) : ('n, 'e) diagram = {
    graph = #graph d, layoutEngine = #layoutEngine d, routing = #routing d, bundling = #bundling d,
    overlap = #overlap d, labels = #labels d, theme = #theme d, title = #title d,
    subtitle = #subtitle d, legendEntries = #legendEntries d, colorbar = #colorbar d,
    sizeLegend = #sizeLegend d, legendPos = #legendPos d, sizePt = #sizePt d,
    limits = #limits d, nodePorts = #nodePorts d, edgePorts = #edgePorts d,
    hierarchy = #hierarchy d, swimlaneOrient = #swimlaneOrient d, swimlanes = #swimlanes d,
    rankConstraints = #rankConstraints d, forceConstraints = #forceConstraints d,
    collapsedClusters = cids, warmStart = #warmStart d, pinned = #pinned d,
    nodeShape = #nodeShape d, nodeSize = #nodeSize d, nodeFill = #nodeFill d,
    nodeStroke = #nodeStroke d, nodeLabel = #nodeLabel d, nodeLabelMode = #nodeLabelMode d,
    edgeColor = #edgeColor d, edgeWidth = #edgeWidth d, edgeDash = #edgeDash d,
    edgeLabel = #edgeLabel d, edgeLabelPos = #edgeLabelPos d, arrowHead = #arrowHead d,
    arrowTail = #arrowTail d, clusterLabel = #clusterLabel d, clusterFill = #clusterFill d
  }

  fun withWarmStart lay (d : ('n, 'e) diagram) : ('n, 'e) diagram = {
    graph = #graph d, layoutEngine = #layoutEngine d, routing = #routing d, bundling = #bundling d,
    overlap = #overlap d, labels = #labels d, theme = #theme d, title = #title d,
    subtitle = #subtitle d, legendEntries = #legendEntries d, colorbar = #colorbar d,
    sizeLegend = #sizeLegend d, legendPos = #legendPos d, sizePt = #sizePt d,
    limits = #limits d, nodePorts = #nodePorts d, edgePorts = #edgePorts d,
    hierarchy = #hierarchy d, swimlaneOrient = #swimlaneOrient d, swimlanes = #swimlanes d,
    rankConstraints = #rankConstraints d, forceConstraints = #forceConstraints d,
    collapsedClusters = #collapsedClusters d, warmStart = SOME lay, pinned = #pinned d,
    nodeShape = #nodeShape d, nodeSize = #nodeSize d, nodeFill = #nodeFill d,
    nodeStroke = #nodeStroke d, nodeLabel = #nodeLabel d, nodeLabelMode = #nodeLabelMode d,
    edgeColor = #edgeColor d, edgeWidth = #edgeWidth d, edgeDash = #edgeDash d,
    edgeLabel = #edgeLabel d, edgeLabelPos = #edgeLabelPos d, arrowHead = #arrowHead d,
    arrowTail = #arrowTail d, clusterLabel = #clusterLabel d, clusterFill = #clusterFill d
  }

  fun withPinned pins (d : ('n, 'e) diagram) : ('n, 'e) diagram = {
    graph = #graph d, layoutEngine = #layoutEngine d, routing = #routing d, bundling = #bundling d,
    overlap = #overlap d, labels = #labels d, theme = #theme d, title = #title d,
    subtitle = #subtitle d, legendEntries = #legendEntries d, colorbar = #colorbar d,
    sizeLegend = #sizeLegend d, legendPos = #legendPos d, sizePt = #sizePt d,
    limits = #limits d, nodePorts = #nodePorts d, edgePorts = #edgePorts d,
    hierarchy = #hierarchy d, swimlaneOrient = #swimlaneOrient d, swimlanes = #swimlanes d,
    rankConstraints = #rankConstraints d, forceConstraints = #forceConstraints d,
    collapsedClusters = #collapsedClusters d, warmStart = #warmStart d, pinned = pins,
    nodeShape = #nodeShape d, nodeSize = #nodeSize d, nodeFill = #nodeFill d,
    nodeStroke = #nodeStroke d, nodeLabel = #nodeLabel d, nodeLabelMode = #nodeLabelMode d,
    edgeColor = #edgeColor d, edgeWidth = #edgeWidth d, edgeDash = #edgeDash d,
    edgeLabel = #edgeLabel d, edgeLabelPos = #edgeLabelPos d, arrowHead = #arrowHead d,
    arrowTail = #arrowTail d, clusterLabel = #clusterLabel d, clusterFill = #clusterFill d
  }

  fun withNodeShape f (d : ('n, 'e) diagram) : ('n, 'e) diagram = {
    graph = #graph d, layoutEngine = #layoutEngine d, routing = #routing d, bundling = #bundling d,
    overlap = #overlap d, labels = #labels d, theme = #theme d, title = #title d,
    subtitle = #subtitle d, legendEntries = #legendEntries d, colorbar = #colorbar d,
    sizeLegend = #sizeLegend d, legendPos = #legendPos d, sizePt = #sizePt d,
    limits = #limits d, nodePorts = #nodePorts d, edgePorts = #edgePorts d,
    hierarchy = #hierarchy d, swimlaneOrient = #swimlaneOrient d, swimlanes = #swimlanes d,
    rankConstraints = #rankConstraints d, forceConstraints = #forceConstraints d,
    collapsedClusters = #collapsedClusters d, warmStart = #warmStart d, pinned = #pinned d,
    nodeShape = SOME f, nodeSize = #nodeSize d, nodeFill = #nodeFill d,
    nodeStroke = #nodeStroke d, nodeLabel = #nodeLabel d, nodeLabelMode = #nodeLabelMode d,
    edgeColor = #edgeColor d, edgeWidth = #edgeWidth d, edgeDash = #edgeDash d,
    edgeLabel = #edgeLabel d, edgeLabelPos = #edgeLabelPos d, arrowHead = #arrowHead d,
    arrowTail = #arrowTail d, clusterLabel = #clusterLabel d, clusterFill = #clusterFill d
  }

  fun withNodeSize f (d : ('n, 'e) diagram) : ('n, 'e) diagram = {
    graph = #graph d, layoutEngine = #layoutEngine d, routing = #routing d, bundling = #bundling d,
    overlap = #overlap d, labels = #labels d, theme = #theme d, title = #title d,
    subtitle = #subtitle d, legendEntries = #legendEntries d, colorbar = #colorbar d,
    sizeLegend = #sizeLegend d, legendPos = #legendPos d, sizePt = #sizePt d,
    limits = #limits d, nodePorts = #nodePorts d, edgePorts = #edgePorts d,
    hierarchy = #hierarchy d, swimlaneOrient = #swimlaneOrient d, swimlanes = #swimlanes d,
    rankConstraints = #rankConstraints d, forceConstraints = #forceConstraints d,
    collapsedClusters = #collapsedClusters d, warmStart = #warmStart d, pinned = #pinned d,
    nodeShape = #nodeShape d, nodeSize = SOME f, nodeFill = #nodeFill d,
    nodeStroke = #nodeStroke d, nodeLabel = #nodeLabel d, nodeLabelMode = #nodeLabelMode d,
    edgeColor = #edgeColor d, edgeWidth = #edgeWidth d, edgeDash = #edgeDash d,
    edgeLabel = #edgeLabel d, edgeLabelPos = #edgeLabelPos d, arrowHead = #arrowHead d,
    arrowTail = #arrowTail d, clusterLabel = #clusterLabel d, clusterFill = #clusterFill d
  }

  fun withNodeFill f (d : ('n, 'e) diagram) : ('n, 'e) diagram = {
    graph = #graph d, layoutEngine = #layoutEngine d, routing = #routing d, bundling = #bundling d,
    overlap = #overlap d, labels = #labels d, theme = #theme d, title = #title d,
    subtitle = #subtitle d, legendEntries = #legendEntries d, colorbar = #colorbar d,
    sizeLegend = #sizeLegend d, legendPos = #legendPos d, sizePt = #sizePt d,
    limits = #limits d, nodePorts = #nodePorts d, edgePorts = #edgePorts d,
    hierarchy = #hierarchy d, swimlaneOrient = #swimlaneOrient d, swimlanes = #swimlanes d,
    rankConstraints = #rankConstraints d, forceConstraints = #forceConstraints d,
    collapsedClusters = #collapsedClusters d, warmStart = #warmStart d, pinned = #pinned d,
    nodeShape = #nodeShape d, nodeSize = #nodeSize d, nodeFill = SOME f,
    nodeStroke = #nodeStroke d, nodeLabel = #nodeLabel d, nodeLabelMode = #nodeLabelMode d,
    edgeColor = #edgeColor d, edgeWidth = #edgeWidth d, edgeDash = #edgeDash d,
    edgeLabel = #edgeLabel d, edgeLabelPos = #edgeLabelPos d, arrowHead = #arrowHead d,
    arrowTail = #arrowTail d, clusterLabel = #clusterLabel d, clusterFill = #clusterFill d
  }

  fun withNodeStroke f (d : ('n, 'e) diagram) : ('n, 'e) diagram = {
    graph = #graph d, layoutEngine = #layoutEngine d, routing = #routing d, bundling = #bundling d,
    overlap = #overlap d, labels = #labels d, theme = #theme d, title = #title d,
    subtitle = #subtitle d, legendEntries = #legendEntries d, colorbar = #colorbar d,
    sizeLegend = #sizeLegend d, legendPos = #legendPos d, sizePt = #sizePt d,
    limits = #limits d, nodePorts = #nodePorts d, edgePorts = #edgePorts d,
    hierarchy = #hierarchy d, swimlaneOrient = #swimlaneOrient d, swimlanes = #swimlanes d,
    rankConstraints = #rankConstraints d, forceConstraints = #forceConstraints d,
    collapsedClusters = #collapsedClusters d, warmStart = #warmStart d, pinned = #pinned d,
    nodeShape = #nodeShape d, nodeSize = #nodeSize d, nodeFill = #nodeFill d,
    nodeStroke = SOME f, nodeLabel = #nodeLabel d, nodeLabelMode = #nodeLabelMode d,
    edgeColor = #edgeColor d, edgeWidth = #edgeWidth d, edgeDash = #edgeDash d,
    edgeLabel = #edgeLabel d, edgeLabelPos = #edgeLabelPos d, arrowHead = #arrowHead d,
    arrowTail = #arrowTail d, clusterLabel = #clusterLabel d, clusterFill = #clusterFill d
  }

  fun withNodeLabel f (d : ('n, 'e) diagram) : ('n, 'e) diagram = {
    graph = #graph d, layoutEngine = #layoutEngine d, routing = #routing d, bundling = #bundling d,
    overlap = #overlap d, labels = #labels d, theme = #theme d, title = #title d,
    subtitle = #subtitle d, legendEntries = #legendEntries d, colorbar = #colorbar d,
    sizeLegend = #sizeLegend d, legendPos = #legendPos d, sizePt = #sizePt d,
    limits = #limits d, nodePorts = #nodePorts d, edgePorts = #edgePorts d,
    hierarchy = #hierarchy d, swimlaneOrient = #swimlaneOrient d, swimlanes = #swimlanes d,
    rankConstraints = #rankConstraints d, forceConstraints = #forceConstraints d,
    collapsedClusters = #collapsedClusters d, warmStart = #warmStart d, pinned = #pinned d,
    nodeShape = #nodeShape d, nodeSize = #nodeSize d, nodeFill = #nodeFill d,
    nodeStroke = #nodeStroke d, nodeLabel = SOME f, nodeLabelMode = #nodeLabelMode d,
    edgeColor = #edgeColor d, edgeWidth = #edgeWidth d, edgeDash = #edgeDash d,
    edgeLabel = #edgeLabel d, edgeLabelPos = #edgeLabelPos d, arrowHead = #arrowHead d,
    arrowTail = #arrowTail d, clusterLabel = #clusterLabel d, clusterFill = #clusterFill d
  }

  fun withNodeLabelMode f (d : ('n, 'e) diagram) : ('n, 'e) diagram = {
    graph = #graph d, layoutEngine = #layoutEngine d, routing = #routing d, bundling = #bundling d,
    overlap = #overlap d, labels = #labels d, theme = #theme d, title = #title d,
    subtitle = #subtitle d, legendEntries = #legendEntries d, colorbar = #colorbar d,
    sizeLegend = #sizeLegend d, legendPos = #legendPos d, sizePt = #sizePt d,
    limits = #limits d, nodePorts = #nodePorts d, edgePorts = #edgePorts d,
    hierarchy = #hierarchy d, swimlaneOrient = #swimlaneOrient d, swimlanes = #swimlanes d,
    rankConstraints = #rankConstraints d, forceConstraints = #forceConstraints d,
    collapsedClusters = #collapsedClusters d, warmStart = #warmStart d, pinned = #pinned d,
    nodeShape = #nodeShape d, nodeSize = #nodeSize d, nodeFill = #nodeFill d,
    nodeStroke = #nodeStroke d, nodeLabel = #nodeLabel d, nodeLabelMode = SOME f,
    edgeColor = #edgeColor d, edgeWidth = #edgeWidth d, edgeDash = #edgeDash d,
    edgeLabel = #edgeLabel d, edgeLabelPos = #edgeLabelPos d, arrowHead = #arrowHead d,
    arrowTail = #arrowTail d, clusterLabel = #clusterLabel d, clusterFill = #clusterFill d
  }

  fun withEdgeColor f (d : ('n, 'e) diagram) : ('n, 'e) diagram = {
    graph = #graph d, layoutEngine = #layoutEngine d, routing = #routing d, bundling = #bundling d,
    overlap = #overlap d, labels = #labels d, theme = #theme d, title = #title d,
    subtitle = #subtitle d, legendEntries = #legendEntries d, colorbar = #colorbar d,
    sizeLegend = #sizeLegend d, legendPos = #legendPos d, sizePt = #sizePt d,
    limits = #limits d, nodePorts = #nodePorts d, edgePorts = #edgePorts d,
    hierarchy = #hierarchy d, swimlaneOrient = #swimlaneOrient d, swimlanes = #swimlanes d,
    rankConstraints = #rankConstraints d, forceConstraints = #forceConstraints d,
    collapsedClusters = #collapsedClusters d, warmStart = #warmStart d, pinned = #pinned d,
    nodeShape = #nodeShape d, nodeSize = #nodeSize d, nodeFill = #nodeFill d,
    nodeStroke = #nodeStroke d, nodeLabel = #nodeLabel d, nodeLabelMode = #nodeLabelMode d,
    edgeColor = SOME f, edgeWidth = #edgeWidth d, edgeDash = #edgeDash d,
    edgeLabel = #edgeLabel d, edgeLabelPos = #edgeLabelPos d, arrowHead = #arrowHead d,
    arrowTail = #arrowTail d, clusterLabel = #clusterLabel d, clusterFill = #clusterFill d
  }

  fun withEdgeWidth f (d : ('n, 'e) diagram) : ('n, 'e) diagram = {
    graph = #graph d, layoutEngine = #layoutEngine d, routing = #routing d, bundling = #bundling d,
    overlap = #overlap d, labels = #labels d, theme = #theme d, title = #title d,
    subtitle = #subtitle d, legendEntries = #legendEntries d, colorbar = #colorbar d,
    sizeLegend = #sizeLegend d, legendPos = #legendPos d, sizePt = #sizePt d,
    limits = #limits d, nodePorts = #nodePorts d, edgePorts = #edgePorts d,
    hierarchy = #hierarchy d, swimlaneOrient = #swimlaneOrient d, swimlanes = #swimlanes d,
    rankConstraints = #rankConstraints d, forceConstraints = #forceConstraints d,
    collapsedClusters = #collapsedClusters d, warmStart = #warmStart d, pinned = #pinned d,
    nodeShape = #nodeShape d, nodeSize = #nodeSize d, nodeFill = #nodeFill d,
    nodeStroke = #nodeStroke d, nodeLabel = #nodeLabel d, nodeLabelMode = #nodeLabelMode d,
    edgeColor = #edgeColor d, edgeWidth = SOME f, edgeDash = #edgeDash d,
    edgeLabel = #edgeLabel d, edgeLabelPos = #edgeLabelPos d, arrowHead = #arrowHead d,
    arrowTail = #arrowTail d, clusterLabel = #clusterLabel d, clusterFill = #clusterFill d
  }

  fun withEdgeDash f (d : ('n, 'e) diagram) : ('n, 'e) diagram = {
    graph = #graph d, layoutEngine = #layoutEngine d, routing = #routing d, bundling = #bundling d,
    overlap = #overlap d, labels = #labels d, theme = #theme d, title = #title d,
    subtitle = #subtitle d, legendEntries = #legendEntries d, colorbar = #colorbar d,
    sizeLegend = #sizeLegend d, legendPos = #legendPos d, sizePt = #sizePt d,
    limits = #limits d, nodePorts = #nodePorts d, edgePorts = #edgePorts d,
    hierarchy = #hierarchy d, swimlaneOrient = #swimlaneOrient d, swimlanes = #swimlanes d,
    rankConstraints = #rankConstraints d, forceConstraints = #forceConstraints d,
    collapsedClusters = #collapsedClusters d, warmStart = #warmStart d, pinned = #pinned d,
    nodeShape = #nodeShape d, nodeSize = #nodeSize d, nodeFill = #nodeFill d,
    nodeStroke = #nodeStroke d, nodeLabel = #nodeLabel d, nodeLabelMode = #nodeLabelMode d,
    edgeColor = #edgeColor d, edgeWidth = #edgeWidth d, edgeDash = SOME f,
    edgeLabel = #edgeLabel d, edgeLabelPos = #edgeLabelPos d, arrowHead = #arrowHead d,
    arrowTail = #arrowTail d, clusterLabel = #clusterLabel d, clusterFill = #clusterFill d
  }

  fun withEdgeLabel f (d : ('n, 'e) diagram) : ('n, 'e) diagram = {
    graph = #graph d, layoutEngine = #layoutEngine d, routing = #routing d, bundling = #bundling d,
    overlap = #overlap d, labels = #labels d, theme = #theme d, title = #title d,
    subtitle = #subtitle d, legendEntries = #legendEntries d, colorbar = #colorbar d,
    sizeLegend = #sizeLegend d, legendPos = #legendPos d, sizePt = #sizePt d,
    limits = #limits d, nodePorts = #nodePorts d, edgePorts = #edgePorts d,
    hierarchy = #hierarchy d, swimlaneOrient = #swimlaneOrient d, swimlanes = #swimlanes d,
    rankConstraints = #rankConstraints d, forceConstraints = #forceConstraints d,
    collapsedClusters = #collapsedClusters d, warmStart = #warmStart d, pinned = #pinned d,
    nodeShape = #nodeShape d, nodeSize = #nodeSize d, nodeFill = #nodeFill d,
    nodeStroke = #nodeStroke d, nodeLabel = #nodeLabel d, nodeLabelMode = #nodeLabelMode d,
    edgeColor = #edgeColor d, edgeWidth = #edgeWidth d, edgeDash = #edgeDash d,
    edgeLabel = SOME f, edgeLabelPos = #edgeLabelPos d, arrowHead = #arrowHead d,
    arrowTail = #arrowTail d, clusterLabel = #clusterLabel d, clusterFill = #clusterFill d
  }

  fun withEdgeLabelPos f (d : ('n, 'e) diagram) : ('n, 'e) diagram = {
    graph = #graph d, layoutEngine = #layoutEngine d, routing = #routing d, bundling = #bundling d,
    overlap = #overlap d, labels = #labels d, theme = #theme d, title = #title d,
    subtitle = #subtitle d, legendEntries = #legendEntries d, colorbar = #colorbar d,
    sizeLegend = #sizeLegend d, legendPos = #legendPos d, sizePt = #sizePt d,
    limits = #limits d, nodePorts = #nodePorts d, edgePorts = #edgePorts d,
    hierarchy = #hierarchy d, swimlaneOrient = #swimlaneOrient d, swimlanes = #swimlanes d,
    rankConstraints = #rankConstraints d, forceConstraints = #forceConstraints d,
    collapsedClusters = #collapsedClusters d, warmStart = #warmStart d, pinned = #pinned d,
    nodeShape = #nodeShape d, nodeSize = #nodeSize d, nodeFill = #nodeFill d,
    nodeStroke = #nodeStroke d, nodeLabel = #nodeLabel d, nodeLabelMode = #nodeLabelMode d,
    edgeColor = #edgeColor d, edgeWidth = #edgeWidth d, edgeDash = #edgeDash d,
    edgeLabel = #edgeLabel d, edgeLabelPos = SOME f, arrowHead = #arrowHead d,
    arrowTail = #arrowTail d, clusterLabel = #clusterLabel d, clusterFill = #clusterFill d
  }

  fun withArrowHead f (d : ('n, 'e) diagram) : ('n, 'e) diagram = {
    graph = #graph d, layoutEngine = #layoutEngine d, routing = #routing d, bundling = #bundling d,
    overlap = #overlap d, labels = #labels d, theme = #theme d, title = #title d,
    subtitle = #subtitle d, legendEntries = #legendEntries d, colorbar = #colorbar d,
    sizeLegend = #sizeLegend d, legendPos = #legendPos d, sizePt = #sizePt d,
    limits = #limits d, nodePorts = #nodePorts d, edgePorts = #edgePorts d,
    hierarchy = #hierarchy d, swimlaneOrient = #swimlaneOrient d, swimlanes = #swimlanes d,
    rankConstraints = #rankConstraints d, forceConstraints = #forceConstraints d,
    collapsedClusters = #collapsedClusters d, warmStart = #warmStart d, pinned = #pinned d,
    nodeShape = #nodeShape d, nodeSize = #nodeSize d, nodeFill = #nodeFill d,
    nodeStroke = #nodeStroke d, nodeLabel = #nodeLabel d, nodeLabelMode = #nodeLabelMode d,
    edgeColor = #edgeColor d, edgeWidth = #edgeWidth d, edgeDash = #edgeDash d,
    edgeLabel = #edgeLabel d, edgeLabelPos = #edgeLabelPos d, arrowHead = SOME f,
    arrowTail = #arrowTail d, clusterLabel = #clusterLabel d, clusterFill = #clusterFill d
  }

  fun withArrowTail f (d : ('n, 'e) diagram) : ('n, 'e) diagram = {
    graph = #graph d, layoutEngine = #layoutEngine d, routing = #routing d, bundling = #bundling d,
    overlap = #overlap d, labels = #labels d, theme = #theme d, title = #title d,
    subtitle = #subtitle d, legendEntries = #legendEntries d, colorbar = #colorbar d,
    sizeLegend = #sizeLegend d, legendPos = #legendPos d, sizePt = #sizePt d,
    limits = #limits d, nodePorts = #nodePorts d, edgePorts = #edgePorts d,
    hierarchy = #hierarchy d, swimlaneOrient = #swimlaneOrient d, swimlanes = #swimlanes d,
    rankConstraints = #rankConstraints d, forceConstraints = #forceConstraints d,
    collapsedClusters = #collapsedClusters d, warmStart = #warmStart d, pinned = #pinned d,
    nodeShape = #nodeShape d, nodeSize = #nodeSize d, nodeFill = #nodeFill d,
    nodeStroke = #nodeStroke d, nodeLabel = #nodeLabel d, nodeLabelMode = #nodeLabelMode d,
    edgeColor = #edgeColor d, edgeWidth = #edgeWidth d, edgeDash = #edgeDash d,
    edgeLabel = #edgeLabel d, edgeLabelPos = #edgeLabelPos d, arrowHead = #arrowHead d,
    arrowTail = SOME f, clusterLabel = #clusterLabel d, clusterFill = #clusterFill d
  }

  fun withClusterLabel f (d : ('n, 'e) diagram) : ('n, 'e) diagram = {
    graph = #graph d, layoutEngine = #layoutEngine d, routing = #routing d, bundling = #bundling d,
    overlap = #overlap d, labels = #labels d, theme = #theme d, title = #title d,
    subtitle = #subtitle d, legendEntries = #legendEntries d, colorbar = #colorbar d,
    sizeLegend = #sizeLegend d, legendPos = #legendPos d, sizePt = #sizePt d,
    limits = #limits d, nodePorts = #nodePorts d, edgePorts = #edgePorts d,
    hierarchy = #hierarchy d, swimlaneOrient = #swimlaneOrient d, swimlanes = #swimlanes d,
    rankConstraints = #rankConstraints d, forceConstraints = #forceConstraints d,
    collapsedClusters = #collapsedClusters d, warmStart = #warmStart d, pinned = #pinned d,
    nodeShape = #nodeShape d, nodeSize = #nodeSize d, nodeFill = #nodeFill d,
    nodeStroke = #nodeStroke d, nodeLabel = #nodeLabel d, nodeLabelMode = #nodeLabelMode d,
    edgeColor = #edgeColor d, edgeWidth = #edgeWidth d, edgeDash = #edgeDash d,
    edgeLabel = #edgeLabel d, edgeLabelPos = #edgeLabelPos d, arrowHead = #arrowHead d,
    arrowTail = #arrowTail d, clusterLabel = SOME f, clusterFill = #clusterFill d
  }

  fun withClusterFill f (d : ('n, 'e) diagram) : ('n, 'e) diagram = {
    graph = #graph d, layoutEngine = #layoutEngine d, routing = #routing d, bundling = #bundling d,
    overlap = #overlap d, labels = #labels d, theme = #theme d, title = #title d,
    subtitle = #subtitle d, legendEntries = #legendEntries d, colorbar = #colorbar d,
    sizeLegend = #sizeLegend d, legendPos = #legendPos d, sizePt = #sizePt d,
    limits = #limits d, nodePorts = #nodePorts d, edgePorts = #edgePorts d,
    hierarchy = #hierarchy d, swimlaneOrient = #swimlaneOrient d, swimlanes = #swimlanes d,
    rankConstraints = #rankConstraints d, forceConstraints = #forceConstraints d,
    collapsedClusters = #collapsedClusters d, warmStart = #warmStart d, pinned = #pinned d,
    nodeShape = #nodeShape d, nodeSize = #nodeSize d, nodeFill = #nodeFill d,
    nodeStroke = #nodeStroke d, nodeLabel = #nodeLabel d, nodeLabelMode = #nodeLabelMode d,
    edgeColor = #edgeColor d, edgeWidth = #edgeWidth d, edgeDash = #edgeDash d,
    edgeLabel = #edgeLabel d, edgeLabelPos = #edgeLabelPos d, arrowHead = #arrowHead d,
    arrowTail = #arrowTail d, clusterLabel = #clusterLabel d, clusterFill = SOME f
  }

  val _ = update

  fun graphOf (d : ('n, 'e) diagram) = #graph d
  fun themeOf (d : ('n, 'e) diagram) = #theme d
  fun layoutEngineOf (d : ('n, 'e) diagram) = #layoutEngine d

  (* ---- TikZ-inspired topology combinators ---- *)

  fun chain (eData : 'e) (ns : 'n list) : ('n, 'e) diagram =
    let
      val n = List.length ns
      val edges = List.tabulate (Int.max (0, n - 1), fn i => (i, i + 1, eData))
    in
      fromEdges Graph.Directed {nodes = ns, edges = edges}
    end

  fun cycle (eData : 'e) (ns : 'n list) : ('n, 'e) diagram =
    let
      val n = List.length ns
      val edges =
        if n <= 1 then []
        else if n = 2 then [(0, 1, eData)]
        else List.tabulate (n, fn i => (i, (i + 1) mod n, eData))
    in
      withLayout (LayoutCircular GraphCircular.defaultSingleCycleOptions)
        (fromEdges Graph.Undirected {nodes = ns, edges = edges})
    end

  fun tree (eData : 'e) (rootTree : 'n tikz_tree) : ('n, 'e) diagram =
    let
      (* Iterative explicit-stack flattening to prevent call-stack overflow. *)
      val maxN = #maxNodes GraphVizLimits.defaultLimits
      val nodesRev = ref ([] : 'n list)
      val edgesRev = ref ([] : (int * int * 'e) list)
      val nextIdR = ref 0
      fun loop [] = ()
        | loop ((parentOpt, nodeT) :: rest) =
            let
              val id = !nextIdR
              val () =
                if id >= maxN then
                  GraphVizLimits.checkNodes (GraphVizLimits.defaultLimits, id + 1)
                else ()
              val () = nextIdR := id + 1
              val (lbl, children) =
                case nodeT of
                  Leaf x => (x, [])
                | Branch (x, cs) => (x, cs)
              val () = nodesRev := lbl :: !nodesRev
              val () =
                case parentOpt of
                  SOME pid => edgesRev := (pid, id, eData) :: !edgesRev
                | NONE => ()
              val childItems = List.map (fn c => (SOME id, c)) children
            in
              loop (childItems @ rest)
            end
      val () = loop [(NONE, rootTree)]
      val g = Graph.fromEdges Graph.Directed {
        nodes = List.rev (!nodesRev),
        edges = List.rev (!edgesRev)
      }
    in
      withLayout (LayoutTree GraphTree.defaultOptions) (diagram g)
    end

  fun grid {rows : int, cols : int, edgeData : 'e} (mkNode : int * int -> 'n) : ('n, 'e) diagram =
    if rows < 0 orelse cols < 0 then
      raiseInvalid "GraphViz.grid: rows and cols must be non-negative"
    else if rows = 0 orelse cols = 0 then
      diagram (Graph.empty Graph.Undirected)
    else
      let
        val lim = GraphVizLimits.defaultLimits
        val maxN = #maxNodes lim
        val () =
          if rows > maxN orelse cols > maxN orelse rows > maxN div cols then
            raise GraphError.GraphError {
              code = GraphError.LimitExceeded,
              message = "GraphViz.grid: rows * cols exceeds maxNodes " ^ Int.toString maxN
            }
          else ()
        val nNodes = rows * cols
        val () = GraphVizLimits.checkNodes (lim, nNodes)
        val nEdges = rows * (cols - 1) + (rows - 1) * cols
        val () = GraphVizLimits.checkEdges (lim, nEdges)
        val nodes = List.tabulate (nNodes, fn idx => mkNode (idx div cols, idx mod cols))
        val hEdges = List.concat (List.tabulate (rows, fn r =>
          List.tabulate (Int.max (0, cols - 1), fn c =>
            (r * cols + c, r * cols + c + 1, edgeData))))
        val vEdges = List.concat (List.tabulate (Int.max (0, rows - 1), fn r =>
          List.tabulate (cols, fn c =>
            (r * cols + c, (r + 1) * cols + c, edgeData))))
        val g = Graph.fromEdges Graph.Undirected {nodes = nodes, edges = hEdges @ vEdges}
      in
        diagram g
      end

  fun cluster (name : string) (d : ('n, 'e) diagram) : ('n, 'e) diagram =
    let
      val g = #graph d
      val n = Graph.nodeCount g
      val nodeIds = Graph.nodeIds g
      val maxId = List.foldl Int.max ~1 nodeIds
      val nSlots = Int.max (n, maxId + 1)
    in
      if nSlots = 0 then d
      else
        let
          val () = GraphVizLimits.checkNodes (#limits d, nSlots)
        in
          case #hierarchy d of
            NONE =>
              let
                val h = GraphHierarchy.flat nSlots
                val d1 = withClusters h d
              in
                withClusterLabel (fn 0 => SOME name
                                   | c => Option.mapPartial (fn f => f c) (#clusterLabel d)) d1
              end
          | SOME h0 =>
              let
                val c0 = GraphHierarchy.clusterCount h0
              in
                if c0 = 0 then
                  let
                    val h = GraphHierarchy.flat nSlots
                    val d1 = withClusters h d
                  in
                    withClusterLabel (fn 0 => SOME name | _ => NONE) d1
                  end
                else
                  (* Wrap existing hierarchy under new root cluster 0; old clusters shift by +1. *)
                  let
                    val oldRoot = GraphHierarchy.root h0
                    val parents = Vector.tabulate (c0 + 1, fn i =>
                      if i = 0 then NONE
                      else
                        case GraphHierarchy.parent (h0, i - 1) of
                          NONE => SOME 0
                        | SOME p => SOME (p + 1))
                    val hN = GraphHierarchy.nodeCount h0
                    val nTotal = Int.max (hN, nSlots)
                    val () = GraphVizLimits.checkNodes (#limits d, nTotal)
                    val nClusters = Vector.tabulate (nTotal, fn u =>
                      if u < hN then GraphHierarchy.nodeCluster (h0, u) + 1 else 0)
                    val hNew = GraphHierarchy.fromParentArray {
                      clusterCount = c0 + 1,
                      clusterParents = parents,
                      nodeClusters = nClusters
                    }
                    val _ = oldRoot
                    val d1 = withClusters hNew d
                    val oldLbl = #clusterLabel d
                    val oldFill = #clusterFill d
                  in
                    withClusterFill (fn c =>
                      if c = 0 then #clusterFill (#theme d)
                      else case oldFill of SOME f => f (c - 1) | NONE => #clusterFill (#theme d))
                      (withClusterLabel (fn c =>
                        if c = 0 then SOME name
                        else case oldLbl of SOME f => f (c - 1) | NONE => NONE) d1)
                  end
              end
        end
    end

  fun connect (d1 : ('n, 'e) diagram, d2 : ('n, 'e) diagram)
              (bridges : (Graph.node_id * Graph.node_id * 'e) list) : ('n, 'e) diagram =
    let
      val g1 = #graph d1
      val g2 = #graph d2
      val () = GraphVizLimits.checkNodes (#limits d1, Graph.nodeCount g1 + Graph.nodeCount g2)
      val () = GraphVizLimits.checkEdges (#limits d1, Graph.edgeCount g1 + Graph.edgeCount g2 + List.length bridges)
      val () = List.app (fn (u1, v2, _) =>
        (if Graph.hasNode (g1, u1) then ()
         else raise GraphError.GraphError {
           code = GraphError.InvalidNode,
           message = "GraphViz.connect: missing source node " ^ Int.toString u1 ^ " in first diagram"
         };
         if Graph.hasNode (g2, v2) then ()
         else raise GraphError.GraphError {
           code = GraphError.InvalidNode,
           message = "GraphViz.connect: missing target node " ^ Int.toString v2 ^ " in second diagram"
         })) bridges

      val nIds1 = Graph.nodeIds g1
      val nIds2 = Graph.nodeIds g2
      val max1 = List.foldl Int.max ~1 nIds1
      val min2 = List.foldl Int.min 0 nIds2
      val off = if min2 < 0 then max1 - min2 + 1 else max1 + 1
      val dir =
        case (Graph.direction g1, Graph.direction g2) of
          (Graph.Directed, Graph.Directed) => Graph.Directed
        | (Graph.Undirected, Graph.Undirected) => Graph.Undirected
        | _ => Graph.Mixed

      val g0 = Graph.emptyWithLimits (Graph.limits g1) dir
      val gWithN1 = List.foldl (fn ((u, lbl), acc) =>
        Graph.addNodeWithId (acc, u, lbl)) g0 (Graph.nodes g1)
      val gWithN = List.foldl (fn ((v, lbl), acc) =>
        Graph.addNodeWithId (acc, v + off, lbl)) gWithN1 (Graph.nodes g2)

      val eMap1 = ref (IntMap.empty : Graph.edge_id IntMap.map)
      val eMap2 = ref (IntMap.empty : Graph.edge_id IntMap.map)
      fun addE (acc, src, dst, data, directed, originFlag, origEid) =
        let
          val (acc', eid) =
            case dir of
              Graph.Mixed =>
                if directed then Graph.addDirectedEdge (acc, {src = src, dst = dst, data = data})
                else Graph.addUndirectedEdge (acc, {src = src, dst = dst, data = data})
            | _ => Graph.addEdge (acc, {src = src, dst = dst, data = data})
          val () =
            case originFlag of
              1 => eMap1 := IntMap.insert (!eMap1, eid, origEid)
            | 2 => eMap2 := IntMap.insert (!eMap2, eid, origEid)
            | _ => ()
        in
          acc'
        end

      val gE1 = List.foldl (fn ((origEid, info), acc) =>
        addE (acc, #src info, #dst info, #data info, #directed info, 1, origEid)) gWithN (Graph.edges g1)
      val gE2 = List.foldl (fn ((origEid, info), acc) =>
        addE (acc, #src info + off, #dst info + off, #data info, #directed info, 2, origEid)) gE1 (Graph.edges g2)
      val defDir = (dir <> Graph.Undirected)
      val gFinal = List.foldl (fn ((u1, v2, ed), acc) =>
        addE (acc, u1, v2 + off, ed, defDir, 0, ~1)) gE2 bridges

      fun dispatchNode (f1Opt, f2Opt) (id, nd) =
        if id <= max1 then
          (case f1Opt of SOME f => SOME (f (id, nd)) | NONE => NONE)
        else
          (case f2Opt of SOME f => SOME (f (id - off, nd)) | NONE => NONE)

      fun dispatchNodeVal (f1Opt, f2Opt, defVal) (id, nd) =
        case dispatchNode (f1Opt, f2Opt) (id, nd) of
          SOME v => v
        | NONE => defVal

      fun mergeOptNode (f1Opt, f2Opt) =
        case (f1Opt, f2Opt) of
          (NONE, NONE) => NONE
        | _ => SOME (fn (id, nd) =>
            if id <= max1 then
              (case f1Opt of SOME f => f (id, nd) | NONE => NONE)
            else
              (case f2Opt of SOME f => f (id - off, nd) | NONE => NONE))

      val _ = dispatchNodeVal
      val em1 = !eMap1
      val em2 = !eMap2

      fun mergeOptEdge (f1Opt, f2Opt) =
        case (f1Opt, f2Opt) of
          (NONE, NONE) => NONE
        | _ => SOME (fn (eid, ed) =>
            case IntMap.find (em1, eid) of
              SOME orig1 => (case f1Opt of SOME f => f (orig1, ed) | NONE => NONE)
            | NONE =>
                (case IntMap.find (em2, eid) of
                   SOME orig2 => (case f2Opt of SOME f => f (orig2, ed) | NONE => NONE)
                 | NONE => NONE))

      val maxAll = List.foldl Int.max ~1 (Graph.nodeIds gFinal)
      val nTotal = maxAll + 1
      val (hierOpt, cLblOpt, cFillOpt) =
        case (#hierarchy d1, #hierarchy d2) of
          (NONE, NONE) => (NONE, #clusterLabel d1, #clusterFill d1)
        | (h1Opt, h2Opt) =>
            let
              val () = GraphVizLimits.checkNodes (#limits d1, nTotal)
              val c1 = case h1Opt of SOME h => GraphHierarchy.clusterCount h | NONE => 1
              val c2 = case h2Opt of SOME h => GraphHierarchy.clusterCount h | NONE => 1
              val totC = 1 + c1 + c2
              val () = GraphVizLimits.checkNodes (#limits d1, nTotal + totC)
              val parents = Vector.tabulate (totC, fn cid =>
                if cid = 0 then NONE
                else if cid <= c1 then
                  (case h1Opt of
                     SOME h =>
                       (case GraphHierarchy.parent (h, cid - 1) of
                          NONE => SOME 0
                        | SOME p => SOME (p + 1))
                   | NONE => SOME 0)
                else
                  (case h2Opt of
                     SOME h =>
                       (case GraphHierarchy.parent (h, cid - 1 - c1) of
                          NONE => SOME 0
                        | SOME p => SOME (p + 1 + c1))
                   | NONE => SOME 0))
              val nodeClus = Vector.tabulate (nTotal, fn u =>
                if u <= max1 then
                  (case h1Opt of
                     SOME h =>
                       if u >= 0 andalso u < GraphHierarchy.nodeCount h then GraphHierarchy.nodeCluster (h, u) + 1
                       else 1
                   | NONE => 1)
                else
                  let val v = u - off
                  in
                    case h2Opt of
                      SOME h =>
                        if v >= 0 andalso v < GraphHierarchy.nodeCount h then GraphHierarchy.nodeCluster (h, v) + 1 + c1
                        else 1 + c1
                    | NONE => 1 + c1
                  end)
              val hMerged = GraphHierarchy.fromParentArray {
                clusterCount = totC,
                clusterParents = parents,
                nodeClusters = nodeClus
              }
              val clFn = fn cid =>
                if cid = 0 then NONE
                else if cid <= c1 then
                  (case #clusterLabel d1 of SOME f => f (cid - 1) | NONE => NONE)
                else
                  (case #clusterLabel d2 of SOME f => f (cid - 1 - c1) | NONE => NONE)
              val cfFn = fn cid =>
                if cid = 0 then #clusterFill (#theme d1)
                else if cid <= c1 then
                  (case #clusterFill d1 of SOME f => f (cid - 1) | NONE => #clusterFill (#theme d1))
                else
                  (case #clusterFill d2 of SOME f => f (cid - 1 - c1) | NONE => #clusterFill (#theme d2))
            in
              (SOME hMerged, SOME clFn, SOME cfFn)
            end

      val dOut = diagram gFinal
      val dOut = withTheme (#theme d1) dOut
      val dOut = withLimits (#limits d1) dOut
      val dOut = case hierOpt of SOME h => withClusters h dOut | NONE => dOut
      val dOut = case cLblOpt of SOME f => withClusterLabel f dOut | NONE => dOut
      val dOut = case cFillOpt of SOME f => withClusterFill f dOut | NONE => dOut
      val dOut = case mergeOptNode (#nodeLabel d1, #nodeLabel d2) of SOME f => withNodeLabel f dOut | NONE => dOut
      val dOut = case mergeOptEdge (#edgeLabel d1, #edgeLabel d2) of SOME f => withEdgeLabel f dOut | NONE => dOut
    in
      dOut
    end

  (* ---- Cluster collapse preprocessing ---- *)

  fun preprocessCollapse (d : ('n, 'e) diagram) : {
        graph : ('n, 'e) Graph.t,
        hierarchy : GraphHierarchy.t option,
        proxyToCluster : GraphHierarchy.cluster_id IntMap.map,
        proxySizes : int IntMap.map,
        nodeToRep : Graph.node_id -> Graph.node_id,
        isProxy : Graph.node_id -> bool
      } =
    let
      val g = #graph d
      val cols = #collapsedClusters d
    in
      case (cols, #hierarchy d) of
        ([], hOpt) => {
          graph = g,
          hierarchy = hOpt,
          proxyToCluster = IntMap.empty,
          proxySizes = IntMap.empty,
          nodeToRep = fn u => u,
          isProxy = fn _ => false
        }
      | (_ :: _, NONE) =>
          raiseInvalid "GraphViz.compile: collapsedClusters requires withClusters hierarchy"
      | (cids, SOME h) =>
          let
            val cCount = GraphHierarchy.clusterCount h
            val () = List.app (fn c =>
              if c < 0 orelse c >= cCount then
                raiseInvalid ("GraphViz.compile: invalid collapsed cluster id " ^ Int.toString c)
              else ()) cids
            val colSet = List.foldl (fn (c, s) => IntSet.add (s, c)) IntSet.empty cids
            (* Keep only maximal collapsed clusters (no ancestor also collapsed). *)
            fun hasCollapsedAncestor (c, steps) =
              if steps > cCount then false
              else
                case GraphHierarchy.parent (h, c) of
                  NONE => false
                | SOME p => IntSet.member (colSet, p) orelse hasCollapsedAncestor (p, steps + 1)
            val maximal = List.filter (fn c => not (hasCollapsedAncestor (c, 0)))
              (IntSet.toList colSet)
            val maxNode = List.foldl Int.max ~1 (Graph.nodeIds g)
            val nextProxyR = ref (maxNode + 1)
            val proxyToClusR = ref IntMap.empty
            val proxySizeR = ref IntMap.empty
            val nodeRepR = ref IntMap.empty
            val proxyDataR = ref IntMap.empty

            val () = List.app (fn cid =>
              let
                val lvs = GraphHierarchy.leaves (h, cid)
                val activeLvs = List.filter (fn u => Graph.hasNode (g, u)) lvs
              in
                case activeLvs of
                  [] => ()
                | u0 :: _ =>
                    let
                      val pid = !nextProxyR
                      val () = nextProxyR := pid + 1
                      val () = proxyToClusR := IntMap.insert (!proxyToClusR, pid, cid)
                      val () = proxySizeR := IntMap.insert (!proxySizeR, pid, List.length activeLvs)
                      val () = proxyDataR := IntMap.insert (!proxyDataR, pid, Graph.nodeLabel (g, u0))
                      val () = List.app (fn u => nodeRepR := IntMap.insert (!nodeRepR, u, pid)) activeLvs
                    in () end
              end) maximal

            val nRepMap = !nodeRepR
            fun repOf u = Option.getOpt (IntMap.find (nRepMap, u), u)
            val p2c = !proxyToClusR
            val pSz = !proxySizeR

            val g0 = Graph.emptyWithLimits (Graph.limits g) (Graph.direction g)
            val g1 = List.foldl (fn ((u, lbl), acc) =>
              if IntMap.member (nRepMap, u) then acc
              else Graph.addNodeWithId (acc, u, lbl)) g0 (Graph.nodes g)
            val g2 = IntMap.foldli (fn (pid, lbl, acc) =>
              Graph.addNodeWithId (acc, pid, lbl)) g1 (!proxyDataR)
            val g3 = List.foldl (fn ((_, info), acc) =>
              let
                val s = repOf (#src info)
                val t = repOf (#dst info)
              in
                if s = t andalso #src info <> #dst info then acc
                else
                  case Graph.direction g of
                    Graph.Mixed =>
                      if #directed info then
                        #1 (Graph.addDirectedEdge (acc, {src = s, dst = t, data = #data info}))
                      else
                        #1 (Graph.addUndirectedEdge (acc, {src = s, dst = t, data = #data info}))
                  | _ => #1 (Graph.addEdge (acc, {src = s, dst = t, data = #data info}))
              end) g2 (Graph.edges g)

            (* Keep hierarchy valid over remaining non-collapsed nodes if any remain. *)
            val remainingMax = List.foldl Int.max ~1 (Graph.nodeIds g3)
            val hierOut =
              if Graph.nodeCount g3 = 0 orelse List.null maximal then NONE
              else
                let
                  val () = GraphVizLimits.checkNodes (#limits d, remainingMax + 1)
                  val hN = GraphHierarchy.nodeCount h
                  val cParentVec = Vector.tabulate (cCount, fn c => GraphHierarchy.parent (h, c))
                  val nClusVec = Vector.tabulate (remainingMax + 1, fn u =>
                    case IntMap.find (p2c, u) of
                      SOME cid => Option.getOpt (GraphHierarchy.parent (h, cid), cid)
                    | NONE =>
                        if u < hN then GraphHierarchy.nodeCluster (h, u) else 0)
                in
                  SOME (GraphHierarchy.fromParentArray {
                    clusterCount = cCount,
                    clusterParents = cParentVec,
                    nodeClusters = nClusVec
                  })
                end
          in
            {
              graph = g3,
              hierarchy = hierOut,
              proxyToCluster = p2c,
              proxySizes = pSz,
              nodeToRep = repOf,
              isProxy = fn u => IntMap.member (p2c, u)
            }
          end
    end

  (* ---- Layout auto-detection & engine execution ---- *)

  fun isPureTree (g : ('n, 'e) Graph.t) : bool =
    let
      val n = Graph.nodeCount g
      val m = Graph.edgeCount g
    in
      n >= 1 andalso m = n - 1 andalso Graph.direction g = Graph.Directed andalso
      let
        val nIds = Graph.nodeIds g
        val roots = List.filter (fn u => Graph.inDegree (g, u) = 0) nIds
        val okDeg = List.all (fn u => Graph.inDegree (g, u) <= 1) nIds
      in
        if not okDeg then false
        else
          case roots of
            [r] =>
              let
                fun bfs ([] : Graph.node_id list, vis : IntSet.set) : bool = IntSet.size vis = n
                  | bfs (u :: qs, vis) =
                      let
                        val (qs', vis') = List.foldl (fn ((_, v, _), (qAcc, vAcc)) =>
                          if IntSet.member (vAcc, v) then (qAcc, vAcc)
                          else (v :: qAcc, IntSet.add (vAcc, v))) (qs, vis) (Graph.outEdges (g, u))
                      in
                        bfs (qs', vis')
                      end
              in
                bfs ([r], IntSet.add (IntSet.empty, r))
              end
          | _ => false
      end
    end

  fun tightenLimits (a : GraphVizLimits.limits, b : GraphVizLimits.limits) : GraphVizLimits.limits = {
    maxNodes = Int.min (#maxNodes a, #maxNodes b),
    maxEdges = Int.min (#maxEdges a, #maxEdges b),
    maxDummyNodes = Int.min (#maxDummyNodes a, #maxDummyNodes b),
    maxQuadtreeDepth = Int.min (#maxQuadtreeDepth a, #maxQuadtreeDepth b),
    maxCrossings = Int.min (#maxCrossings a, #maxCrossings b),
    maxIterations = Int.min (#maxIterations a, #maxIterations b),
    minSoftening = Real.max (#minSoftening a, #minSoftening b)
  }

  fun withRouteLimits (lim : GraphVizLimits.limits, r : GraphRoute.options) : GraphRoute.options = {
    mode = #mode r,
    curved = #curved r,
    edgeCurve = #edgeCurve r,
    selfLoop = #selfLoop r,
    edgeSelfLoop = #edgeSelfLoop r,
    fanSpacingPt = #fanSpacingPt r,
    obstaclePaddingPt = #obstaclePaddingPt r,
    portStubPt = #portStubPt r,
    bendPenaltyPt = #bendPenaltyPt r,
    crossingPenaltyPt = #crossingPenaltyPt r,
    splineTension = #splineTension r,
    clipEndpoints = #clipEndpoints r,
    edgePorts = #edgePorts r,
    limits = tightenLimits (lim, #limits r)
  }

  fun withOverlapLimits (lim : GraphVizLimits.limits, ov : GraphOverlap.options) : GraphOverlap.options = {
    algorithm = #algorithm ov,
    paddingPt = #paddingPt ov,
    maxIterations = #maxIterations ov,
    preserveOrder = #preserveOrder ov,
    stepScale = #stepScale ov,
    limits = tightenLimits (lim, #limits ov)
  }

  fun isFiniteBox (b : G.box) : bool =
    Real.isFinite (#minX b) andalso Real.isFinite (#minY b)
    andalso Real.isFinite (#maxX b) andalso Real.isFinite (#maxY b)

  fun isTableShape (s : GraphShape.t) : bool =
    case s of
      GraphShape.Record => true
    | GraphShape.MRecord => true
    | GraphShape.UmlClass => true
    | _ => false

  fun compileInternal (book : FontBook.t) (d : ('n, 'e) diagram)
                      : compiled_graph * (int * G.box) vector =
    let
      val () = GraphVizLimits.validate (#limits d)
      val () = GraphVizLimits.checkNodes (#limits d, Graph.nodeCount (#graph d))
      val () = GraphVizLimits.checkEdges (#limits d, Graph.edgeCount (#graph d))
      val () =
        case #sizePt d of
          NONE => ()
        | SOME (w, h) =>
            if Real.isFinite w andalso w > 0.0 andalso Real.isFinite h andalso h > 0.0 then ()
            else raiseInvalid "GraphViz.compile: sizePt must be positive and finite"

      val theme = #theme d
      val prep = preprocessCollapse d
      val g = #graph prep
      val hier = #hierarchy prep
      val p2c = #proxyToCluster prep
      val pSz = #proxySizes prep
      val repOf = #nodeToRep prep

      fun nodeTextOpt (u : Graph.node_id) : string option =
        case IntMap.find (p2c, u) of
          SOME cid =>
            (case #clusterLabel d of
               SOME f =>
                 (case f cid of
                    SOME s => SOME s
                  | NONE =>
                      let val cnt = Option.getOpt (IntMap.find (pSz, u), 0)
                      in SOME ("Cluster " ^ Int.toString cid ^ " (" ^ Int.toString cnt ^ ")") end)
             | NONE =>
                 let val cnt = Option.getOpt (IntMap.find (pSz, u), 0)
                 in SOME ("Cluster " ^ Int.toString cid ^ " (" ^ Int.toString cnt ^ ")") end)
        | NONE =>
            (case (#nodeLabel d, Graph.findNode (g, u)) of
               (SOME f, SOME nd) => f (u, nd)
             | (NONE, _) =>
                 (case #labels d of
                    SOME lOpts => Option.map #text (#nodeLabel lOpts u)
                  | NONE => NONE)
             | _ => NONE)

      fun nodeShapeFor (u : Graph.node_id) : GraphShape.t =
        if IntMap.member (p2c, u) then GraphShape.Folder
        else
          case (#nodeShape d, Graph.findNode (g, u)) of
            (SOME f, SOME nd) => f (u, nd)
          | _ => #nodeShape theme

      fun nodeSizeFor (u : Graph.node_id) : G.size =
        case (#nodeSize d, Graph.findNode (g, u)) of
          (SOME f, SOME nd) =>
            let val sz = f (u, nd)
            in
              if Real.isFinite (#width sz) andalso #width sz > 0.0
                 andalso Real.isFinite (#height sz) andalso #height sz > 0.0 then sz
              else {width = 36.0, height = 24.0}
            end
        | _ =>
            let
              val shp = nodeShapeFor u
              val pad = #nodePaddingPt theme
            in
              case nodeTextOpt u of
                NONE => {width = 36.0, height = 24.0}
              | SOME txt =>
                  if isTableShape shp then
                    let
                      val tbl = GraphShape.layoutTableShape {
                        shape = shp,
                        book = book,
                        typeface = #typeface (#base theme),
                        fontSizePt = #labelSizePt theme,
                        label = txt,
                        fill = SOME (#nodeFill theme),
                        stroke = #nodeStroke theme,
                        strokeWidthPt = #nodeStrokeWidthPt theme,
                        textColor = #labelColor theme
                      }
                    in
                      #size tbl
                    end
                  else
                    let
                      val sz = GraphLabel.measureText {
                        book = book,
                        typeface = #typeface (#base theme),
                        fontSizePt = #labelSizePt theme,
                        maxWidthPt = NONE
                      } txt
                    in
                      {
                        width = Real.max (34.0, #width sz + 2.0 * pad),
                        height = Real.max (22.0, #height sz + 1.6 * pad)
                      }
                    end
            end

      val () = List.app (fn (_, pt) =>
        if G.isFinitePoint pt then ()
        else raiseInvalid "GraphViz.compile: pinned position must be finite") (#pinned d)
      val remappedPins = List.map (fn (u, pt) => (repOf u, pt)) (#pinned d)
      val pinMap = List.foldl (fn ((u, pt), m) => IntMap.insert (m, u, pt)) IntMap.empty remappedPins
      fun isPinned u = IntMap.member (pinMap, u)

      fun remapRankC (rc : GraphLayered.rank_constraint) : GraphLayered.rank_constraint =
        case rc of
          GraphLayered.RankSame us => GraphLayered.RankSame (List.map repOf us)
        | GraphLayered.RankMin us => GraphLayered.RankMin (List.map repOf us)
        | GraphLayered.RankMax us => GraphLayered.RankMax (List.map repOf us)
        | GraphLayered.RankSource us => GraphLayered.RankSource (List.map repOf us)
        | GraphLayered.RankSink us => GraphLayered.RankSink (List.map repOf us)

      fun remapForceC (fc : GraphForce.constraint) : GraphForce.constraint =
        case fc of
          GraphForce.SepX {left, right, gap} => GraphForce.SepX {left = repOf left, right = repOf right, gap = gap}
        | GraphForce.SepY {top, bottom, gap} => GraphForce.SepY {top = repOf top, bottom = repOf bottom, gap = gap}
        | GraphForce.AlignX us => GraphForce.AlignX (List.map repOf us)
        | GraphForce.AlignY us => GraphForce.AlignY (List.map repOf us)

      fun remapSwimlane (sl : GraphLayered.swimlane_spec) : GraphLayered.swimlane_spec = {
        id = #id sl, label = #label sl, order = #order sl,
        nodes = List.map repOf (#nodes sl), minSizePt = #minSizePt sl
      }

      val rankCs = List.map remapRankC (#rankConstraints d)
      val forceCs = List.map remapForceC (#forceConstraints d)
      val lanes = List.map remapSwimlane (#swimlanes d)

      val nPortsFn =
        case #nodePorts d of
          SOME f => (fn u => if IntMap.member (p2c, u) then NONE else f u)
        | NONE => (fn _ => NONE)
      val ePortsFn =
        case #edgePorts d of
          SOME f => f
        | NONE => (fn _ => NONE)

      fun injectLayered (opts : GraphLayered.options) : GraphLayered.options = {
        rankdir = #rankdir opts,
        cycleBreaker = #cycleBreaker opts,
        rankAssigner = #rankAssigner opts,
        crossingMinimizer = #crossingMinimizer opts,
        coordAssigner = #coordAssigner opts,
        edgeRouter = #edgeRouter opts,
        nodesepPt = #nodesepPt opts,
        ranksepPt = #ranksepPt opts,
        clusterPaddingPt = #clusterPaddingPt opts,
        defaultNodeSize = #defaultNodeSize opts,
        defaultNodeShape = nodeShapeFor 0,
        nodeSize = nodeSizeFor,
        nodeShape = nodeShapeFor,
        nodePorts = case #nodePorts d of SOME _ => nPortsFn | NONE => #nodePorts opts,
        edgePorts = case #edgePorts d of SOME _ => ePortsFn | NONE => #edgePorts opts,
        rankConstraints = if List.null rankCs then #rankConstraints opts else rankCs @ #rankConstraints opts,
        hierarchy = case hier of SOME _ => hier | NONE => #hierarchy opts,
        hyperedges = #hyperedges opts,
        swimlaneOrientation =
          if #swimlaneOrient d <> GraphLayered.LaneNone then #swimlaneOrient d else #swimlaneOrientation opts,
        swimlanes = if List.null lanes then #swimlanes opts else lanes,
        limits = #limits d,
        crossingPasses = #crossingPasses opts,
        phaseHooks = #phaseHooks opts
      }

      fun injectForce (opts : GraphForce.options) : GraphForce.options =
        let
          val alg =
            if not (List.null forceCs) andalso #algorithm opts <> GraphForce.IpsepCola then
              GraphForce.IpsepCola
            else #algorithm opts
          val cola0 = #cola opts
          val cola' = {
            edgeLengthPt = #edgeLengthPt cola0,
            constraints = if List.null forceCs then #constraints cola0 else forceCs @ #constraints cola0,
            preventOverlap = #preventOverlap cola0,
            nodePaddingPt = #nodePaddingPt cola0,
            clusterPaddingPt = #clusterPaddingPt cola0,
            linearSolver = #linearSolver cola0
          }
        in
          {
            algorithm = alg,
            maxIterations = #maxIterations opts,
            tol = #tol opts,
            seed = #seed opts,
            edgeWeight = #edgeWeight opts,
            defaultNodeSize = #defaultNodeSize opts,
            defaultNodeShape = #nodeShape theme,
            nodeSize = nodeSizeFor,
            nodeShape = nodeShapeFor,
            initialPositions = #initialPositions opts,
            warmStart = case #warmStart d of SOME l => SOME l | NONE => #warmStart opts,
            pinned = if List.null remappedPins then #pinned opts else isPinned,
            pinnedPositions = if List.null remappedPins then #pinnedPositions opts else remappedPins,
            hierarchy = case hier of SOME _ => hier | NONE => #hierarchy opts,
            limits = #limits d,
            stress = #stress opts,
            pivotMds = #pivotMds opts,
            cola = cola',
            spectral = #spectral opts,
            fr = #fr opts,
            sfdp = #sfdp opts,
            fmmm = #fmmm opts,
            forceAtlas2 = #forceAtlas2 opts,
            openOrd = #openOrd opts,
            clusterOrganic = #clusterOrganic opts
          }
        end

      fun injectOrtho (opts : GraphOrtho.options) : GraphOrtho.options =
        let
          val initPosFn =
            case #warmStart d of
              SOME ws => SOME (fn u =>
                case GraphGeom.findNode (ws, u) of SOME ng => #center ng | NONE => G.origin)
            | NONE => #initialPos opts
        in
          {
            algorithm = #algorithm opts,
            compactor = #compactor opts,
            gridStepPt = #gridStepPt opts,
            nodesepPt = #nodesepPt opts,
            ranksepPt = #ranksepPt opts,
            defaultNodeSize = #defaultNodeSize opts,
            defaultNodeShape = #nodeShape theme,
            nodeSize = nodeSizeFor,
            nodeShape = nodeShapeFor,
            initialPos = initPosFn,
            limits = #limits d
          }
        end

      fun injectTree (opts : GraphTree.options) : GraphTree.options = {
        mode = #mode opts,
        orientation = #orientation opts,
        edgeRouting = #edgeRouting opts,
        nonTreePolicy = #nonTreePolicy opts,
        root = #root opts,
        compact = #compact opts,
        alignLeaves = #alignLeaves opts,
        siblingSepPt = #siblingSepPt opts,
        subtreeSepPt = #subtreeSepPt opts,
        levelSepPt = #levelSepPt opts,
        ringSepPt = #ringSepPt opts,
        componentGapPt = #componentGapPt opts,
        startAngleDeg = #startAngleDeg opts,
        sweepDeg = #sweepDeg opts,
        defaultNodeSize = #defaultNodeSize opts,
        defaultNodeShape = #nodeShape theme,
        nodeSize = nodeSizeFor,
        nodeShape = nodeShapeFor,
        edgeLength = #edgeLength opts,
        nodeHeight = #nodeHeight opts,
        limits = #limits d
      }

      fun injectCircular (opts : GraphCircular.options) : GraphCircular.options = {
        mode = #mode opts,
        orderMethod = #orderMethod opts,
        edgeRouting = #edgeRouting opts,
        root = #root opts,
        nodeSepPt = #nodeSepPt opts,
        blockSepPt = #blockSepPt opts,
        componentGapPt = #componentGapPt opts,
        minRadiusPt = #minRadiusPt opts,
        startAngleDeg = #startAngleDeg opts,
        clockwise = #clockwise opts,
        siftRounds = #siftRounds opts,
        defaultNodeSize = #defaultNodeSize opts,
        defaultNodeShape = #nodeShape theme,
        nodeSize = nodeSizeFor,
        nodeShape = nodeShapeFor,
        limits = #limits d
      }

      fun injectHierarchy (opts : GraphHierarchyLayout.options) : GraphHierarchyLayout.options = {
        mode = #mode opts,
        orientation = #orientation opts,
        packStrategy = #packStrategy opts,
        bounds = #bounds opts,
        paddingPt = #paddingPt opts,
        gapPt = #gapPt opts,
        innerRadiusPt = #innerRadiusPt opts,
        ringWidthPt = #ringWidthPt opts,
        startAngleDeg = #startAngleDeg opts,
        sweepDeg = #sweepDeg opts,
        targetAspect = #targetAspect opts,
        clusterWeight = #clusterWeight opts,
        nodeWeight = #nodeWeight opts,
        defaultNodeSize = #defaultNodeSize opts,
        nodeSize = nodeSizeFor,
        limits = #limits d
      }

      fun injectRelational (opts : GraphRelational.options) : GraphRelational.options = {
        mode = #mode opts,
        nodeOrder = #nodeOrder opts,
        linearAxis = #linearAxis opts,
        arcSide = #arcSide opts,
        hivePartition = #hivePartition opts,
        focusMode = #focusMode opts,
        edgeWeight = #edgeWeight opts,
        nodeMetric = #nodeMetric opts,
        nodeSepPt = #nodeSepPt opts,
        ringSepPt = #ringSepPt opts,
        innerRadiusPt = #innerRadiusPt opts,
        outerRadiusPt = #outerRadiusPt opts,
        chordRadiusPt = #chordRadiusPt opts,
        chordThicknessPt = #chordThicknessPt opts,
        chordGapDeg = #chordGapDeg opts,
        proportionalSectors = #proportionalSectors opts,
        arcHeightRatio = #arcHeightRatio opts,
        cellSizePt = #cellSizePt opts,
        axisAnglesDeg = #axisAnglesDeg opts,
        focusRings = #focusRings opts,
        defaultNodeSize = #defaultNodeSize opts,
        nodeSize = nodeSizeFor,
        limits = #limits d
      }

      (* 1. Run primary layout engine *)
      val lay0 =
        if Graph.nodeCount g = 0 then GraphGeom.emptyLayout
        else
          case #layoutEngine d of
            LayoutAuto =>
              if not (List.null forceCs) orelse not (List.null remappedPins)
                 orelse Option.isSome (#warmStart d) then
                GraphForce.layout (injectForce GraphForce.defaultOptions) g
              else if Option.isSome (#nodePorts d) orelse not (List.null lanes)
                      orelse not (List.null rankCs) then
                GraphLayered.layout (injectLayered GraphLayered.defaultOptions) g
              else if isPureTree g andalso not (Option.isSome hier) then
                GraphTree.layout (injectTree GraphTree.defaultOptions) g
              else if Graph.direction g = Graph.Directed then
                GraphLayered.layout (injectLayered GraphLayered.defaultOptions) g
              else if Graph.nodeCount g <= 250 then
                GraphForce.layout (injectForce GraphForce.defaultOptions) g
              else
                GraphForce.layout (injectForce (GraphForce.withAlgorithm GraphForce.YifanHuSfdp GraphForce.defaultOptions)) g
          | LayoutLayered opts => GraphLayered.layout (injectLayered opts) g
          | LayoutOrtho opts => GraphOrtho.layout (injectOrtho opts) g
          | LayoutForce opts => GraphForce.layout (injectForce opts) g
          | LayoutTree opts => GraphTree.layout (injectTree opts) g
          | LayoutCircular opts => GraphCircular.layout (injectCircular opts) g
          | LayoutHierarchy opts =>
              (case hier of
                 SOME h => GraphHierarchyLayout.layoutWithHierarchy (injectHierarchy opts) (g, h)
               | NONE => GraphHierarchyLayout.layout (injectHierarchy opts) g)
          | LayoutRelational opts => GraphRelational.layout (injectRelational opts) g
          | LayoutFixed fixedLay =>
              let
                val () = GraphVizLimits.checkNodes (#limits d, Vector.length (#nodes fixedLay))
                val () = GraphVizLimits.checkEdges (#limits d, Vector.length (#edges fixedLay))
              in
                if Graph.edgeCount g > 0 andalso Vector.length (#edges fixedLay) = 0 then
                  GraphRoute.routeEdges (withRouteLimits (#limits d, GraphRoute.defaultOptions)) (g, fixedLay)
                else fixedLay
              end

      (* 2. Optional overlap removal *)
      val lay1 =
        case #overlap d of
          NONE => lay0
        | SOME ovOpts =>
            let
              val layOv = GraphOverlap.removeOverlaps (withOverlapLimits (#limits d, ovOpts)) lay0
            in
              if not (Option.isSome (#routing d)) andalso not (Option.isSome (#bundling d))
                 andalso Graph.edgeCount g > 0 then
                GraphRoute.routeEdges (withRouteLimits (#limits d, GraphRoute.defaultOptions)) (g, layOv)
              else layOv
            end

      (* 3. Optional edge routing & bundling *)
      val lay2 =
        case (#routing d, #bundling d) of
          (SOME rOpts, _) => GraphRoute.routeEdges (withRouteLimits (#limits d, rOpts)) (g, lay1)
        | (NONE, SOME bOpts) =>
            (case hier of
               SOME h => GraphRoute.bundleHierarchical bOpts (g, h, lay1)
             | NONE => GraphRoute.routeEdges (withRouteLimits (#limits d, GraphRoute.defaultOptions)) (g, lay1))
        | (NONE, NONE) => lay1

      (* 4. Label placement *)
      val lBase =
        case #labels d of
          SOME lo => lo
        | NONE => GraphLabel.defaultOptions book

      fun resolveNodeLblSpec (u : Graph.node_id) : GraphLabel.node_label_spec option =
        let
          val shp = nodeShapeFor u
        in
          if isTableShape shp then NONE
          else
            case nodeTextOpt u of
              SOME txt =>
                if txt = "" then NONE
                else
                  let
                    val md =
                      case (#nodeLabelMode d, Graph.findNode (g, u)) of
                        (SOME mf, SOME nd) => mf (u, nd)
                      | _ =>
                          (case #nodeLabel lBase u of
                             SOME sp => #mode sp
                           | NONE => GraphLabel.NodeLabelInternal)
                  in
                    SOME {text = txt, mode = md}
                  end
            | NONE => #nodeLabel lBase u
        end

      fun resolveEdgeLblSpec (eid : Graph.edge_id) : GraphLabel.edge_label_spec option =
        case (#edgeLabel d, Graph.findEdge (g, eid)) of
          (SOME f, SOME info) =>
            (case f (eid, #data info) of
               NONE => NONE
             | SOME txt =>
                 if txt = "" then NONE
                 else
                   let
                     val pos =
                       case #edgeLabelPos d of
                         SOME pf => pf (eid, #data info)
                       | NONE => GraphLabel.EdgeLabelMidpoint
                   in
                     SOME {text = txt, pos = pos}
                   end)
        | _ => #edgeLabel lBase eid

      fun resolveClusterLbl (cid : GraphHierarchy.cluster_id) : string option =
        case #clusterLabel d of
          SOME f => f cid
        | NONE => #clusterLabel lBase cid

      val labelOpts : GraphLabel.options = {
        solver = #solver lBase,
        book = book,
        typeface = #typeface (#base theme),
        nodeFontSizePt = #labelSizePt theme,
        edgeFontSizePt = #edgeLabelSizePt theme,
        portFontSizePt = #portFontSizePt lBase,
        clusterFontSizePt = #clusterFontSizePt lBase,
        paddingPt = #paddingPt lBase,
        edgeOffsetPt = #edgeOffsetPt lBase,
        portOffsetPt = #portOffsetPt lBase,
        maxWidthPt = #maxWidthPt lBase,
        seed = #seed lBase,
        maxIterations = #maxIterations lBase,
        nodeLabel = resolveNodeLblSpec,
        edgeLabel = resolveEdgeLblSpec,
        portLabel = #portLabel lBase,
        clusterLabel = resolveClusterLbl,
        limits = #limits d
      }
      val lay3 = GraphLabel.placeLabels labelOpts (g, lay2)

      (* 5. Compute worldBox, title/subtitle, legends, screenRectPt, and exact affine view *)
      val worldBox : G.box =
        case #bounds lay3 of
          G.Box b =>
            if isFiniteBox b then b
            else {minX = 0.0, minY = 0.0, maxX = 100.0, maxY = 80.0}
        | G.EmptyBox => {minX = 0.0, minY = 0.0, maxX = 100.0, maxY = 80.0}
      val worldW = Real.max (1.0e~6, #maxX worldBox - #minX worldBox)
      val worldH = Real.max (1.0e~6, #maxY worldBox - #minY worldBox)

      fun layoutTitlePara (szPt : real, maxW : real, txt : string) : FontLayout.paragraph option =
        if txt = "" then NONE
        else
          SOME (VizText.layoutText {
            book = book,
            theme = #base theme,
            sizePt = szPt,
            maxWidthPt = if maxW > 30.0 then SOME maxW else NONE,
            align = FontLayout.AlignCenter,
            tabularNums = true
          } txt)

      val hasLegendEntries = not (List.null (#legendEntries d))
      val hasCb = Option.isSome (#colorbar d)
      val hasSzLeg = Option.isSome (#sizeLegend d)
      val showLegend = (#legendPos d <> LegendNone) andalso (hasLegendEntries orelse hasCb orelse hasSzLeg)

      val initW =
        case #sizePt d of
          SOME (w, _) => w
        | NONE => Real.max (180.0, worldW + 40.0 + (if showLegend then 110.0 else 0.0))

      val titlePara = layoutTitlePara (#titleSizePt (#base theme), initW - 24.0, #title d)
      val subPara = layoutTitlePara (#subtitleSizePt (#base theme), initW - 24.0, #subtitle d)
      val titleH = case titlePara of SOME tp => #heightPt tp + 6.0 | NONE => 0.0
      val subH = case subPara of SOME sp => #heightPt sp + 4.0 | NONE => 0.0
      val topPad =
        if titleH + subH > 0.0 then titleH + subH + 12.0
        else 14.0

      val margin = 16.0
      val legMeasuredOpt =
        if showLegend andalso hasLegendEntries then
          SOME (VizLegend.measure {
            book = book, theme = #base theme,
            fontSizePt = #smallSizePt (#base theme), entries = #legendEntries d
          })
        else NONE
      val legCardW = case legMeasuredOpt of SOME m => #widthPt m | NONE => 0.0
      val legCardH = case legMeasuredOpt of SOME m => #heightPt m | NONE => 0.0
      val cbW = if showLegend andalso hasCb then 56.0 else 0.0
      val cbBottomH = if showLegend andalso hasCb then 38.0 else 0.0
      val szLegInfoOpt =
        if showLegend then
          case #sizeLegend d of
            SOME sl =>
              SOME (VizLegend.buildSizeLegend {
                book = book, theme = #base theme,
                origin = G.origin, fontSizePt = #smallSizePt (#base theme), spec = sl
              })
          | NONE => NONE
        else NONE
      val szLegW = case szLegInfoOpt of SOME r => #widthPt r | NONE => 0.0
      val szLegH = case szLegInfoOpt of SOME r => #heightPt r | NONE => 0.0
      val rightLegW = Real.max (legCardW, Real.max (cbW, szLegW))
      val bottomLegH = Real.max (legCardH, Real.max (cbBottomH, szLegH))

      val effectiveLegPos =
        if not showLegend then LegendNone
        else if #legendPos d = LegendAuto then LegendOutsideRight
        else #legendPos d

      val rightReserved =
        if effectiveLegPos = LegendOutsideRight andalso rightLegW > 0.0 then rightLegW + 16.0
        else 0.0
      val bottomReserved =
        if effectiveLegPos = LegendOutsideBottom andalso bottomLegH > 0.0 then bottomLegH + 16.0
        else 0.0

      val (canvasW, canvasH, screenRectPt) =
        case #sizePt d of
          SOME (w, h) =>
            let
              val rx0 = margin
              val ry0 = topPad
              val rx1 = Real.max (rx0 + 24.0, w - margin - rightReserved)
              val ry1 = Real.max (ry0 + 24.0, h - margin - bottomReserved)
            in
              (w, h, {minX = rx0, minY = ry0, maxX = rx1, maxY = ry1})
            end
        | NONE =>
            let
              val cw = Real.max (180.0, worldW + 2.0 * margin + rightReserved)
              val ch = Real.max (120.0, worldH + topPad + margin + bottomReserved)
              val rx0 = margin
              val ry0 = topPad
              val rx1 = Real.max (rx0 + 24.0, cw - margin - rightReserved)
              val ry1 = Real.max (ry0 + 24.0, ch - margin - bottomReserved)
            in
              (cw, ch, {minX = rx0, minY = ry0, maxX = rx1, maxY = ry1})
            end

      val rectW = Real.max (1.0, #maxX screenRectPt - #minX screenRectPt)
      val rectH = Real.max (1.0, #maxY screenRectPt - #minY screenRectPt)
      val scaleVal = Real.min (rectW / worldW, rectH / worldH)
      val sSafe = if Real.isFinite scaleVal andalso scaleVal > 1.0e~9 then scaleVal else 1.0
      val ox = #minX screenRectPt + 0.5 * (rectW - worldW * sSafe)
      val oy = #minY screenRectPt + 0.5 * (rectH - worldH * sSafe)
      val wx0 = #minX worldBox
      val wy0 = #minY worldBox

      fun worldToScreen (p : G.point) : G.point =
        G.pt (ox + sSafe * (#x p - wx0), oy + sSafe * (#y p - wy0))

      fun screenToWorld (p : G.point) : G.point =
        G.pt (wx0 + (#x p - ox) / sSafe, wy0 + (#y p - oy) / sSafe)

      val affineMat =
        G.mul (G.translate (ox, oy),
               G.mul (G.scale (sSafe, sSafe), G.translate (~wx0, ~wy0)))

      val fittedLay = GraphGeom.transformLayout affineMat lay3

      val view : graph_view = {
        screenRectPt = screenRectPt,
        worldBox = worldBox,
        worldToScreen = worldToScreen,
        screenToWorld = screenToWorld
      }

      (* 6. Render scene elements with Tagged picking & collect R-tree entries *)
      val nextTagR = ref 1
      val hitsRev = ref ([] : (int * hit_target) list)
      val rtreeRev = ref ([] : (int * G.box) list)
      val hitIdxR = ref 0

      fun regHit (tgt : hit_target, bx : G.box) : int =
        let
          val tid = !nextTagR
          val idx = !hitIdxR
        in
          nextTagR := tid + 1;
          hitIdxR := idx + 1;
          hitsRev := (tid, tgt) :: !hitsRev;
          if isFiniteBox bx then
            let
              val nb = {
                minX = Real.min (#minX bx, #maxX bx),
                minY = Real.min (#minY bx, #maxY bx),
                maxX = Real.max (#minX bx, #maxX bx),
                maxY = Real.max (#minY bx, #maxY bx)
              }
            in
              rtreeRev := (idx, nb) :: !rtreeRev
            end
          else ();
          tid
        end

      fun boxOfSegs (segs : G.segment list) : G.box =
        case segs of
          [] => {minX = 0.0, minY = 0.0, maxX = 0.0, maxY = 0.0}
        | _ =>
            let
              val bb = List.foldl (fn (s, acc) =>
                G.unionBBox (acc, G.Box (G.segmentBounds s))) G.EmptyBox segs
            in
              case bb of
                G.Box b => G.padBox 2.0 b
              | G.EmptyBox => {minX = 0.0, minY = 0.0, maxX = 0.0, maxY = 0.0}
            end

      fun segEndTangent (s : G.segment) : real =
        let
          val pEnd = G.segmentEnd s
          val pRef =
            case s of
              G.SegLine (a, _) => a
            | G.SegQuad (_, b, _) => if G.dist (b, pEnd) > 1.0e~6 then b else G.segmentStart s
            | G.SegCubic (_, b, c, _) =>
                if G.dist (c, pEnd) > 1.0e~6 then c
                else if G.dist (b, pEnd) > 1.0e~6 then b
                else G.segmentStart s
            | G.SegArc _ => G.evalSegment (s, 0.92)
          val dx = #x pEnd - #x pRef
          val dy = #y pEnd - #y pRef
        in
          if Real.abs dx + Real.abs dy <= 1.0e~12 then 0.0
          else Math.atan2 (dy, dx)
        end

      fun segStartTangent (s : G.segment) : real =
        let
          val pStart = G.segmentStart s
          val pRef =
            case s of
              G.SegLine (_, b) => b
            | G.SegQuad (_, b, _) => if G.dist (b, pStart) > 1.0e~6 then b else G.segmentEnd s
            | G.SegCubic (_, b, c, _) =>
                if G.dist (b, pStart) > 1.0e~6 then b
                else if G.dist (c, pStart) > 1.0e~6 then c
                else G.segmentEnd s
            | G.SegArc _ => G.evalSegment (s, 0.08)
          val dx = #x pStart - #x pRef
          val dy = #y pStart - #y pRef
        in
          if Real.abs dx + Real.abs dy <= 1.0e~12 then 0.0
          else Math.atan2 (dy, dx)
        end

      fun trimLastSeg (segs : G.segment list, trimPt : real) : G.segment list =
        if trimPt <= 1.0e~6 then segs
        else
          case List.rev segs of
            [] => []
          | last :: revInit =>
              let
                val len = G.segmentLength last
              in
                if len <= trimPt + 0.5 then segs
                else
                  let
                    val pEnd = G.segmentEnd last
                    val ang = segEndTangent last
                    val pNew = G.pt (#x pEnd - trimPt * Math.cos ang, #y pEnd - trimPt * Math.sin ang)
                    val last' =
                      case last of
                        G.SegLine (a, _) => G.SegLine (a, pNew)
                      | G.SegQuad (a, b, _) => G.SegQuad (a, b, pNew)
                      | G.SegCubic (a, b, c, _) => G.SegCubic (a, b, c, pNew)
                      | G.SegArc _ => last
                  in
                    List.rev (last' :: revInit)
                  end
              end

      fun trimFirstSeg (segs : G.segment list, trimPt : real) : G.segment list =
        if trimPt <= 1.0e~6 then segs
        else
          case segs of
            [] => []
          | first :: rest =>
              let val len = G.segmentLength first
              in
                if len <= trimPt + 0.5 then segs
                else
                  let
                    val pStart = G.segmentStart first
                    val ang = segStartTangent first
                    val pNew = G.pt (#x pStart - trimPt * Math.cos ang, #y pStart - trimPt * Math.sin ang)
                    val first' =
                      case first of
                        G.SegLine (_, b) => G.SegLine (pNew, b)
                      | G.SegQuad (_, b, c) => G.SegQuad (pNew, b, c)
                      | G.SegCubic (_, b, c, d) => G.SegCubic (pNew, b, c, d)
                      | G.SegArc _ => first
                  in
                    first' :: rest
                  end
              end

      (* Clusters *)
      val clusterSty : P.stroke_style = {
        widthPt = #clusterStrokeWidthPt theme,
        cap = P.CapRound, join = P.JoinRound,
        dash = #clusterDash theme, dashOffset = 0.0
      }
      val clusterNodes = Vector.foldr (fn (cg : GraphGeom.cluster_geom, acc) =>
        let
          val cid = #cluster cg
          val fillC =
            case #clusterFill d of
              SOME f => f cid
            | NONE => #clusterFill theme
          val tid = regHit (HitCluster cid, #box cg)
          val nd = Draw.FillAndStroke {
            contours = P.roundedRect (#box cg, #clusterCornerRadiusPt theme, #clusterCornerRadiusPt theme),
            rule = Draw.NonZero,
            fill = Draw.Solid fillC,
            style = clusterSty,
            stroke = Draw.Solid (#clusterStroke theme)
          }
        in
          Draw.Tagged {id = tid, role = "cluster", child = nd} :: acc
        end) [] (#clusters fittedLay)

      (* Edges + Arrowheads *)
      val defaultDirArrow : DrawArrow.spec = [{
        prim = DrawArrow.ArrowNormal,
        side = DrawArrow.SideBoth,
        fill = DrawArrow.Filled
      }]
      val edgeNodes = Vector.foldr (fn (eg : GraphGeom.edge_geom, acc) =>
        let
          val eid = #edge eg
          val edgeInfoOpt = Graph.findEdge (g, eid)
          val col =
            case (#edgeColor d, edgeInfoOpt) of
              (SOME f, SOME info) => f (eid, #data info)
            | _ => #edgeStroke theme
          val lw =
            case (#edgeWidth d, edgeInfoOpt) of
              (SOME f, SOME info) =>
                let val w0 = f (eid, #data info)
                in if Real.isFinite w0 then Real.max (0.2, w0) else #edgeWidthPt theme end
            | _ => #edgeWidthPt theme
          val dash =
            case (#edgeDash d, edgeInfoOpt) of
              (SOME f, SOME info) => f (eid, #data info)
            | _ => #edgeDash theme
          val isDir =
            case edgeInfoOpt of
              SOME info => #directed info
            | NONE => Graph.direction g = Graph.Directed
          val headSpec =
            case (#arrowHead d, edgeInfoOpt) of
              (SOME f, SOME info) => f (eid, #data info)
            | _ => if isDir then defaultDirArrow else []
          val tailSpec =
            case (#arrowTail d, edgeInfoOpt) of
              (SOME f, SOME info) => f (eid, #data info)
            | _ => []

          val segs0 = #segments eg
          val (headNode, trimH) =
            if List.null headSpec orelse List.null segs0 then (Draw.Empty, 0.0)
            else
              let
                val last = List.last segs0
                val res = DrawArrow.placeArrow {
                  spec = headSpec,
                  tip = G.segmentEnd last,
                  tangentAngleRad = segEndTangent last,
                  sizePt = #arrowSizePt theme,
                  strokeWidthPt = lw,
                  color = col
                }
              in (#node res, #trimDistPt res) end
          val (tailNode, trimT) =
            if List.null tailSpec orelse List.null segs0 then (Draw.Empty, 0.0)
            else
              let
                val first = List.hd segs0
                val res = DrawArrow.placeArrow {
                  spec = tailSpec,
                  tip = G.segmentStart first,
                  tangentAngleRad = segStartTangent first,
                  sizePt = #arrowSizePt theme,
                  strokeWidthPt = lw,
                  color = col
                }
              in (#node res, #trimDistPt res) end
          val segsTrimmed = trimFirstSeg (trimLastSeg (segs0, trimH), trimT)
          val strokeN =
            if List.null segsTrimmed then Draw.Empty
            else
              Draw.Stroke {
                contours = [segsTrimmed],
                style = {widthPt = lw, cap = P.CapRound, join = P.JoinRound, dash = dash, dashOffset = 0.0},
                paint = Draw.Solid col
              }
          val juncNodes = List.map (fn jp =>
            Draw.Fill {contours = P.circle (jp, Real.max (1.8, lw * 1.6)), rule = Draw.NonZero, paint = Draw.Solid col})
            (#junctionPoints eg)
          val tid = regHit (HitEdge eid, boxOfSegs segs0)
          val item = Draw.Tagged {
            id = tid, role = "edge",
            child = Draw.Group ([strokeN, headNode, tailNode] @ juncNodes)
          }
        in
          item :: acc
        end) [] (#edges fittedLay)

      (* Nodes *)
      val nodeNodes = Vector.foldr (fn (ng : GraphGeom.node_geom, acc) =>
        let
          val uid = #node ng
          val infoOpt = Graph.findNode (g, uid)
          val isColProxy = IntMap.member (p2c, uid)
          val fillC =
            if isColProxy then #clusterFill theme
            else
              case (#nodeFill d, infoOpt) of
                (SOME f, SOME nd) => f (uid, nd)
              | _ => #nodeFill theme
          val strokeC =
            if isColProxy then #clusterStroke theme
            else
              case (#nodeStroke d, infoOpt) of
                (SOME f, SOME nd) => f (uid, nd)
              | _ => #nodeStroke theme
          val sty : P.stroke_style = {
            widthPt = if isColProxy then Real.max (1.2, #nodeStrokeWidthPt theme * 1.4) else #nodeStrokeWidthPt theme,
            cap = P.CapRound, join = P.JoinRound,
            dash = [], dashOffset = 0.0
          }
          val baseNode =
            if isTableShape (#shape ng) then
              case nodeTextOpt uid of
                SOME txt =>
                  let
                    val tbl = GraphShape.layoutTableShape {
                      shape = #shape ng,
                      book = book,
                      typeface = #typeface (#base theme),
                      fontSizePt = #labelSizePt theme,
                      label = txt,
                      fill = SOME fillC,
                      stroke = strokeC,
                      strokeWidthPt = #widthPt sty,
                      textColor = #labelColor theme
                    }
                    val bw = Real.max (1.0, #width (#size tbl))
                    val bh = Real.max (1.0, #height (#size tbl))
                    val bx = #box ng
                    val sx = (#maxX bx - #minX bx) / bw
                    val sy = (#maxY bx - #minY bx) / bh
                    val m = G.mul (G.translate (#minX bx, #minY bx), G.scale (sx, sy))
                  in
                    Draw.Transform (m, #node tbl)
                  end
              | NONE =>
                  GraphShape.render {
                    shape = #shape ng, box = #box ng,
                    fill = SOME (Draw.Solid fillC), stroke = SOME (Draw.Solid strokeC), strokeStyle = sty
                  }
            else
              GraphShape.render {
                shape = #shape ng, box = #box ng,
                fill = SOME (Draw.Solid fillC), stroke = SOME (Draw.Solid strokeC), strokeStyle = sty
              }
          val shadowed =
            if #nodeShadow theme then
              Draw.DropShadow {
                dxPt = 1.5, dyPt = 2.0, blurRadiusPt = 2.5,
                color = Color.withAlpha 0.22 Color.black,
                child = baseNode
              }
            else baseNode
          val tgt =
            case IntMap.find (p2c, uid) of
              SOME cid => HitCluster cid
            | NONE => HitNode uid
          val tid = regHit (tgt, #box ng)
        in
          Draw.Tagged {id = tid, role = "node", child = shadowed} :: acc
        end) [] (#nodes fittedLay)

      (* Ports *)
      val portNodes = Vector.foldr (fn (pg : GraphGeom.port_geom, acc) =>
        let
          val r = Real.max (1.8, 0.5 * #portSizePt theme)
          val px = #x (#pos pg)
          val py = #y (#pos pg)
          val bx : G.box = {minX = px - r, minY = py - r, maxX = px + r, maxY = py + r}
          val tid = regHit (HitPort {node = #node pg, port = #port pg}, bx)
          val nd = Draw.FillAndStroke {
            contours = P.circle (#pos pg, r),
            rule = Draw.NonZero,
            fill = Draw.Solid (#portFill theme),
            style = {widthPt = 0.6, cap = P.CapRound, join = P.JoinRound, dash = [], dashOffset = 0.0},
            stroke = Draw.Solid (#portStroke theme)
          }
        in
          Draw.Tagged {id = tid, role = "port", child = nd} :: acc
        end) [] (#ports fittedLay)

      (* Labels *)
      val labelNodes = Vector.foldr (fn (lg : GraphGeom.label_geom, acc) =>
        if #text lg = "" then acc
        else
          let
            val (sz, col, halo, hitTgt, role) =
              case #owner lg of
                GraphGeom.LabelNode u =>
                  let val tgt = case IntMap.find (p2c, u) of SOME cid => HitCluster cid | NONE => HitNodeLabel u
                  in (#labelSizePt theme, #labelColor theme, NONE, tgt, "node_label") end
              | GraphGeom.LabelEdge e =>
                  (#edgeLabelSizePt theme, #edgeLabelColor theme, #labelHaloColor theme, HitEdgeLabel e, "edge_label")
              | GraphGeom.LabelPort (u, p) =>
                  (#edgeLabelSizePt theme, #edgeLabelColor theme, #labelHaloColor theme, HitPort {node = u, port = p}, "port_label")
              | GraphGeom.LabelCluster c =>
                  (#labelSizePt theme, #labelColor theme, #labelHaloColor theme, HitCluster c, "cluster_label")
            val tid = regHit (hitTgt, #box lg)
            val nd = GraphLabel.renderLabel {
              book = book,
              typeface = #typeface (#base theme),
              fontSizePt = sz,
              paint = Draw.Solid col,
              haloColor = halo,
              haloWidthPt = 1.4,
              label = lg
            }
          in
            Draw.Tagged {id = tid, role = role, child = nd} :: acc
          end) [] (#labels fittedLay)

      (* Title & Subtitle *)
      val titleNode =
        case titlePara of
          NONE => Draw.Empty
        | SOME tp =>
            Draw.Tagged {
              id = ~1, role = "title",
              child = Draw.Paragraph {
                origin = G.pt (0.5 * (canvasW - #widthPt tp), 5.0),
                paragraph = tp,
                paint = Draw.Solid (#foreground (#base theme))
              }
            }
      val subNode =
        case subPara of
          NONE => Draw.Empty
        | SOME sp =>
            Draw.Tagged {
              id = ~1, role = "subtitle",
              child = Draw.Paragraph {
                origin = G.pt (0.5 * (canvasW - #widthPt sp), 5.0 + titleH),
                paragraph = sp,
                paint = Draw.Solid (#mutedForeground (#base theme))
              }
            }

      (* Legends *)
      val legendNodes =
        if not showLegend then []
        else
          let
            val legMargin = 8.0
            val isOutsideBottom = (effectiveLegPos = LegendOutsideBottom)
            val legX0 =
              case effectiveLegPos of
                LegendOutsideRight => #maxX screenRectPt + 10.0
              | LegendOutsideBottom => margin
              | LegendTopLeft => #minX screenRectPt + legMargin
              | LegendBottomLeft => #minX screenRectPt + legMargin
              | _ => Real.max (margin, canvasW - margin - rightLegW)
            val xCursorR = ref legX0
            val yCursorR = ref (
              case effectiveLegPos of
                LegendOutsideBottom => #maxY screenRectPt + 10.0
              | LegendBottomLeft => Real.max (topPad, canvasH - margin - 120.0)
              | LegendBottomRight => Real.max (topPad, canvasH - margin - 120.0)
              | _ => topPad + 4.0)
            val nodesAcc = ref ([] : Draw.node list)

            val () =
              case legMeasuredOpt of
                NONE => ()
              | SOME m =>
                  let
                    val origX = !xCursorR
                    val origY = !yCursorR
                    val mappedEntries = List.map (fn ent : VizLegend.entry =>
                      let
                        val bx : G.box = {minX = origX, minY = origY, maxX = origX + #widthPt m, maxY = origY + #heightPt m}
                        val tid = regHit (HitLegendItem (#label ent), bx)
                      in
                        {
                          label = #label ent,
                          color = #color ent,
                          dash = #dash ent,
                          isPatch = #isPatch ent,
                          marker = #marker ent,
                          tagId = tid
                        }
                      end) (#legendEntries d)
                    val m' = VizLegend.measure {
                      book = book, theme = #base theme,
                      fontSizePt = #smallSizePt (#base theme), entries = mappedEntries
                    }
                    val legN = VizLegend.build {
                      theme = #base theme, origin = G.pt (origX, origY),
                      fontSizePt = #smallSizePt (#base theme), measured = m'
                    }
                  in
                    nodesAcc := legN :: !nodesAcc;
                    if isOutsideBottom then xCursorR := origX + #widthPt m' + 14.0
                    else yCursorR := origY + #heightPt m' + 10.0
                  end

            val () =
              case #colorbar d of
                NONE => ()
              | SOME cbSpec =>
                  if isOutsideBottom then
                    let
                      val origX = !xCursorR
                      val origY = !yCursorR
                      val cbLen = Real.min (120.0, Real.max (60.0, canvasW - origX - margin))
                      val rect : G.box = {minX = origX, minY = origY + 2.0, maxX = origX + cbLen, maxY = origY + 14.0}
                      val cbSpecH : VizLegend.colorbar_spec = {
                        colorScale = #colorScale cbSpec,
                        minVal = #minVal cbSpec,
                        maxVal = #maxVal cbSpec,
                        label = #label cbSpec,
                        orientation = VizLegend.Horizontal
                      }
                      val cbN = VizLegend.buildColorbar {
                        book = book, theme = #base theme,
                        rect = rect, fontSizePt = #smallSizePt (#base theme), spec = cbSpecH
                      }
                      val lblStr = Option.getOpt (#label cbSpec, "Scale")
                      val tid = regHit (HitLegendItem lblStr, {minX = origX, minY = origY, maxX = origX + cbLen, maxY = origY + 36.0})
                    in
                      nodesAcc := Draw.Tagged {id = tid, role = "legend_item", child = cbN} :: !nodesAcc;
                      xCursorR := origX + cbLen + 14.0
                    end
                  else
                    let
                      val origX = !xCursorR
                      val origY = !yCursorR
                      val cbH = Real.min (110.0, Real.max (48.0, canvasH - origY - margin - 10.0))
                      val rect : G.box = {minX = origX, minY = origY, maxX = origX + 12.0, maxY = origY + cbH}
                      val cbN = VizLegend.buildColorbar {
                        book = book, theme = #base theme,
                        rect = rect, fontSizePt = #smallSizePt (#base theme), spec = cbSpec
                      }
                      val lblStr = Option.getOpt (#label cbSpec, "Scale")
                      val tid = regHit (HitLegendItem lblStr, {minX = origX, minY = origY, maxX = origX + 52.0, maxY = origY + cbH})
                    in
                      nodesAcc := Draw.Tagged {id = tid, role = "legend_item", child = cbN} :: !nodesAcc;
                      yCursorR := origY + cbH + 14.0
                    end

            val () =
              case #sizeLegend d of
                NONE => ()
              | SOME slSpec =>
                  let
                    val origX = !xCursorR
                    val origY = !yCursorR
                    val slRes = VizLegend.buildSizeLegend {
                      book = book, theme = #base theme,
                      origin = G.pt (origX, origY),
                      fontSizePt = #smallSizePt (#base theme), spec = slSpec
                    }
                    val lblStr = Option.getOpt (#title slSpec, "Size")
                    val tid = regHit (HitLegendItem lblStr, {
                      minX = origX, minY = origY,
                      maxX = origX + #widthPt slRes, maxY = origY + #heightPt slRes
                    })
                  in
                    nodesAcc := Draw.Tagged {id = tid, role = "legend_item", child = #node slRes} :: !nodesAcc
                  end
          in
            List.rev (!nodesAcc)
          end

      val scene : Draw.scene = {
        widthPt = canvasW,
        heightPt = canvasH,
        background = SOME (#background (#base theme)),
        root = Draw.Group (
          clusterNodes @ edgeNodes @ nodeNodes @ portNodes @ labelNodes
          @ [titleNode, subNode] @ legendNodes
        )
      }

      val hitsArr = VectorSort.sort (fn ((a, _), (b, _)) => Int.compare (a, b))
        (Vector.fromList (List.rev (!hitsRev)))
      val rtEntries = Vector.fromList (List.rev (!rtreeRev))
      val spatialIndex = Geom2dSpatial.bulkLoadRtree rtEntries
      val metrics = LayoutMetrics.evaluate (g, fittedLay)
      val cg : compiled_graph = {
        scene = scene,
        layout = fittedLay,
        metrics = metrics,
        view = view,
        hits = hitsArr,
        spatialIndex = spatialIndex
      }
    in
      (cg, rtEntries)
    end

  fun compile (book : FontBook.t) (d : ('n, 'e) diagram) : compiled_graph =
    #1 (compileInternal book d)

  fun hitTargetKey (h : hit_target) : string =
    case h of
      HitNode u => "N:" ^ Int.toString u
    | HitEdge e => "E:" ^ Int.toString e
    | HitPort {node, port} => "P:" ^ Int.toString node ^ ":" ^ port
    | HitCluster c => "C:" ^ Int.toString c
    | HitNodeLabel u => "NL:" ^ Int.toString u
    | HitEdgeLabel e => "EL:" ^ Int.toString e
    | HitLegendItem s => "L:" ^ s

  fun dedupHits (xs : hit_target list) : hit_target list =
    let
      fun go ([], _, acc) = List.rev acc
        | go (h :: rest, seen, acc) =
            let val k = hitTargetKey h
            in
              if StringSet.member (seen, k) then go (rest, seen, acc)
              else go (rest, StringSet.add (seen, k), h :: acc)
            end
    in
      go (xs, StringSet.empty, [])
    end

  fun hitTestGraph (cg : compiled_graph, pt : G.point, tolPt : real) : hit_target list =
    if not (G.isFinitePoint pt) orelse not (Real.isFinite tolPt) orelse tolPt < 0.0 then []
    else
      let
        val ids = Draw.hitTest (#scene cg, pt, tolPt)
        val hitsVec = #hits cg
        fun lookup id =
          case BinarySearch.find (fn ((k, _), target) => Int.compare (k, target)) (hitsVec, id) of
            SOME i => SOME (#2 (Vector.sub (hitsVec, i)))
          | NONE => NONE
      in
        if Vector.length hitsVec = 0 then []
        else dedupHits (List.mapPartial lookup ids)
      end

  fun regionQuery (cg : compiled_graph, bx : G.box) : hit_target list =
    if not (Real.isFinite (#minX bx) andalso Real.isFinite (#minY bx)
            andalso Real.isFinite (#maxX bx) andalso Real.isFinite (#maxY bx)) then []
    else
      let
        val normB : G.box = {
          minX = Real.min (#minX bx, #maxX bx),
          minY = Real.min (#minY bx, #maxY bx),
          maxX = Real.max (#minX bx, #maxX bx),
          maxY = Real.max (#minY bx, #maxY bx)
        }
        val idxs = Geom2dSpatial.queryRtreeBox (#spatialIndex cg, normB)
        val hitsVec = #hits cg
        val n = Vector.length hitsVec
        val targets = List.mapPartial (fn i =>
          if i >= 0 andalso i < n then SOME (#2 (Vector.sub (hitsVec, i)))
          else NONE) idxs
      in
        dedupHits targets
      end

  (* ---- VizFigure Panel Bridge ---- *)

  exception GraphPanelPayload of compiled_graph * (int * G.box) vector

  fun shiftCompiled (dx : real, dy : real, cg : compiled_graph,
                     rtEntries : (int * G.box) vector) : compiled_graph =
    if Real.abs dx <= 1.0e~12 andalso Real.abs dy <= 1.0e~12 then cg
    else
      let
        val v0 = #view cg
        val sr0 = #screenRectPt v0
        val sr1 : G.box = {
          minX = #minX sr0 + dx, minY = #minY sr0 + dy,
          maxX = #maxX sr0 + dx, maxY = #maxY sr0 + dy
        }
        val w2s = #worldToScreen v0
        val s2w = #screenToWorld v0
        val view1 : graph_view = {
          screenRectPt = sr1,
          worldBox = #worldBox v0,
          worldToScreen = fn p => let val q = w2s p in G.pt (#x q + dx, #y q + dy) end,
          screenToWorld = fn q => s2w (G.pt (#x q - dx, #y q - dy))
        }
        val lay1 = GraphGeom.translateLayout (dx, dy) (#layout cg)
        fun shiftBox b = {
          minX = #minX b + dx, minY = #minY b + dy,
          maxX = #maxX b + dx, maxY = #maxY b + dy
        }
        val shiftedEntries = Vector.map (fn (idx, bx) => (idx, shiftBox bx)) rtEntries
        val sc0 = #scene cg
        val sc1 : Draw.scene = {
          widthPt = #widthPt sc0,
          heightPt = #heightPt sc0,
          background = #background sc0,
          root = Draw.translate (dx, dy) (#root sc0)
        }
      in
        {
          scene = sc1,
          layout = lay1,
          metrics = #metrics cg,
          view = view1,
          hits = #hits cg,
          spatialIndex = Geom2dSpatial.bulkLoadRtree shiftedEntries
        }
      end

  fun toPanel (d : ('n, 'e) diagram) : VizFigure.panel =
    let
      val defSz =
        case #sizePt d of
          SOME sz => sz
        | NONE => (320.0, 220.0)
    in
      VizFigure.makePanel {
        sizePt = defSz,
        render = fn book => fn {panelId = _, nextTag, overrideSizePt} =>
          let
            val dUse =
              case overrideSizePt of
                SOME (w, h) => withSizePt (w, h) d
              | NONE => d
            val (cg0, rtEntries) = compileInternal book dUse
            (* Offset tag ids by (nextTag - 1) so VizFigure tags remain disjoint across panels. *)
            val tagOff = nextTag - 1
            fun shiftNodeTags (n : Draw.node) : Draw.node =
              case n of
                Draw.Tagged {id, role, child} =>
                  Draw.Tagged {
                    id = if id > 0 then id + tagOff else id,
                    role = role,
                    child = shiftNodeTags child
                  }
              | Draw.Group ns => Draw.Group (List.map shiftNodeTags ns)
              | Draw.Transform (m, c) => Draw.Transform (m, shiftNodeTags c)
              | Draw.Clip {contours, rule, child} =>
                  Draw.Clip {contours = contours, rule = rule, child = shiftNodeTags child}
              | Draw.Mask {mode, mask, child} =>
                  Draw.Mask {mode = mode, mask = shiftNodeTags mask, child = shiftNodeTags child}
              | Draw.Opacity (a, c) => Draw.Opacity (a, shiftNodeTags c)
              | Draw.Blend (b, c) => Draw.Blend (b, shiftNodeTags c)
              | Draw.DropShadow {dxPt, dyPt, blurRadiusPt, color, child} =>
                  Draw.DropShadow {
                    dxPt = dxPt, dyPt = dyPt, blurRadiusPt = blurRadiusPt,
                    color = color, child = shiftNodeTags child
                  }
              | _ => n
            val sc0 = #scene cg0
            val sc1 =
              if tagOff = 0 then sc0
              else {
                widthPt = #widthPt sc0,
                heightPt = #heightPt sc0,
                background = #background sc0,
                root = shiftNodeTags (#root sc0)
              }
            val hits1 =
              if tagOff = 0 then #hits cg0
              else Vector.map (fn (id, tgt) => (id + tagOff, tgt)) (#hits cg0)
            val cg1 : compiled_graph = {
              scene = sc1,
              layout = #layout cg0,
              metrics = #metrics cg0,
              view = #view cg0,
              hits = hits1,
              spatialIndex = #spatialIndex cg0
            }
            val maxUsed = Vector.foldl (fn ((id, _), m) => Int.max (id, m)) (nextTag - 1) hits1
          in
            {
              scene = sc1,
              nextTag = maxUsed + 1,
              payload = SOME (GraphPanelPayload (cg1, rtEntries))
            }
          end
      }
    end

  fun extractPanels (comp : VizFigure.compiled) : compiled_graph list =
    Vector.foldr (fn (cp : VizFigure.compiled_panel, acc) =>
      case #payload cp of
        SOME (GraphPanelPayload (cg, rtEntries)) =>
          let
            val r = #screenRectPt cp
            val cgShifted = shiftCompiled (#minX r, #minY r, cg, rtEntries)
            val cgWithScene : compiled_graph = {
              scene = #scene comp,
              layout = #layout cgShifted,
              metrics = #metrics cgShifted,
              view = #view cgShifted,
              hits = #hits cgShifted,
              spatialIndex = #spatialIndex cgShifted
            }
          in
            cgWithScene :: acc
          end
      | _ => acc) [] (#panels comp)

  fun toDraw (book : FontBook.t) (d : ('n, 'e) diagram) : Draw.scene =
    #scene (compile book d)

  fun toImage (book : FontBook.t, opts : VizText.image_options) (d : ('n, 'e) diagram) : Image.t =
    VizFigure.toImage (book, opts) (VizFigure.single (toPanel d))
end
