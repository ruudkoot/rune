(* Standalone and embeddable TikZ/PGF `.tex` export for compiled `GraphViz`
   diagrams and explicit `GraphGeom.layout` scenes.

   Area: Graphics *)
signature GRAPH_VIZ_TIKZ =
sig
  (* ---- Types ---- *)

  (* Options controlling TikZ and PGF `.tex` code generation. *)
  type tikz_options = {
    standalone : bool,
    documentClass : string,
    scale : real,
    unit : string,
    emitPreambleLibraries : bool,
    nodeFillDefault : Color.t option,
    nodeStrokeDefault : Color.t option,
    edgeStrokeDefault : Color.t option,
    useCalcCoords : bool,
    flipY : bool,
    showPorts : bool,
    showClusters : bool,
    title : string option
  }

  (* ---- Defaults and TikZ export ---- *)

  (* Default TikZ export options emitting an embeddable `tikzpicture` body.

     Example: `not (#standalone defaultTikzOptions) andalso #flipY defaultTikzOptions` *)
  val defaultTikzOptions : tikz_options

  (* Standalone TikZ export options emitting a complete `.tex` document.

     Example: `#standalone standaloneTikzOptions andalso #documentClass standaloneTikzOptions = "article"` *)
  val standaloneTikzOptions : tikz_options

  (* `toTikz opts cg` renders compiled graph `cg` to clean TikZ/PGF `.tex`
     source using `opts`.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `#scale opts` is
     non-positive or non-finite.

     Example: `let val d = GraphViz.withNodeLabel (fn (_, s) => SOME s) (GraphViz.chain () ["A", "B"]) val cg = GraphViz.compile (FontBook.default ()) d val tex = toTikz defaultTikzOptions cg in String.isSubstring "\\begin{tikzpicture}" tex andalso String.isSubstring "\\end{tikzpicture}" tex end` *)
  val toTikz : tikz_options -> GraphViz.compiled_graph -> string

  (* `toTikzFromLayout opts spec` renders an explicit `GraphGeom.layout` and
     `Graph.t` to TikZ/PGF `.tex` source.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `#scale opts` is
     non-positive or non-finite.

     Example: `let val g = Graph.fromEdges Graph.Directed {nodes = ["N0"], edges = []} val lay = GraphGeom.makeLayout {nodes = Vector.fromList [{node = 0, box = {minX = 0.0, minY = 0.0, maxX = 30.0, maxY = 20.0}, center = Geom2d.pt (15.0, 10.0), shape = GraphShape.Box}], ports = Vector.fromList [], clusters = Vector.fromList [], edges = Vector.fromList [], labels = Vector.fromList []} val tex = toTikzFromLayout standaloneTikzOptions {graph = g, layout = lay, nodeLabel = fn (_, s) => SOME s, edgeLabel = fn _ => NONE} in String.isSubstring "\\documentclass" tex end` *)
  val toTikzFromLayout : tikz_options -> {
    graph : ('n, 'e) Graph.t,
    layout : GraphGeom.layout,
    nodeLabel : Graph.node_id * 'n -> string option,
    edgeLabel : Graph.edge_id * 'e -> string option
  } -> string
end
