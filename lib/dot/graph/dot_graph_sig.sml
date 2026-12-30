(* Bidirectional conversion between `DotAst.graph` and `lib/graph`'s
   `(DotAttr.node_attrs, DotAttr.edge_attrs) Graph.t * GraphHierarchy.t`.

   Area: Data formats *)
signature DOT_GRAPH =
sig
  (* Full conversion result including node/cluster name tables and graph attributes. *)
  type conversion = {
    graph : (DotAttr.node_attrs, DotAttr.edge_attrs) Graph.t,
    hierarchy : GraphHierarchy.t,
    graphAttrs : DotAttr.graph_attrs,
    nodeNames : string vector,
    nameToNode : Graph.node_id StringMap.map,
    clusterNames : string option vector,
    clusterAttrs : DotAttr.cluster_attrs vector
  }

  (* `toGraphWithMap g` converts a `DotAst.graph` into a `Graph.t`, `GraphHierarchy.t`,
     and node/cluster metadata under `DotLimits.defaultLimits`.

     Expands chained edges (`a -> b -> c`), subgraph endpoints (`{a b} -> {c d}`),
     scoped `node`/`edge`/`graph` default attributes, port/compass suffixes, and
     `strict` edge deduplication.

     Raises: `DotError.DotError` on exceeded limits, mismatched edge operators, or invalid attribute values. *)
  val toGraphWithMap : DotAst.graph -> conversion

  (* `toGraphWithLimits lim g` converts `g` while enforcing `lim`.

     Raises: `DotError.DotError` on invalid limits, exceeded limits, mismatched edge operators, or invalid attribute values. *)
  val toGraphWithLimits : DotLimits.limits -> DotAst.graph -> conversion

  (* `toGraph g` converts `g` into `(graph, hierarchy)`.

     Raises: `DotError.DotError` on exceeded limits, mismatched edge operators, or invalid attribute values.

     Example: `let val (gr, _) = DotGraph.toGraph (DotParse.parse "digraph G { a -> b; }") val r = DotGraph.toGraphWithMap (DotParse.parse "digraph G { a -> b; }") in Vector.length (#nodeNames r) = 2 end` *)
  val toGraph : DotAst.graph -> (DotAttr.node_attrs, DotAttr.edge_attrs) Graph.t * GraphHierarchy.t

  (* `fromGraph spec g` converts an arbitrary `('n, 'e) Graph.t` into a `DotAst.graph`.

     Uses the provided node naming, attribute, and optional cluster hierarchy callbacks. *)
  val fromGraph : {
    kind : DotAst.graph_kind,
    strict : bool,
    id : DotAst.id option,
    graphAttrs : DotAttr.graph_attrs option,
    nodeName : Graph.node_id * 'n -> string,
    nodeAttrs : Graph.node_id * 'n -> DotAst.attr list,
    edgeAttrs : Graph.edge_id * 'e -> DotAst.attr list,
    hierarchy : GraphHierarchy.t option,
    clusterName : (GraphHierarchy.cluster_id -> string option) option,
    clusterAttrs : (GraphHierarchy.cluster_id -> DotAst.attr list) option
  } -> ('n, 'e) Graph.t -> DotAst.graph

  (* `fromAttrGraph spec (g, h)` converts `(DotAttr.node_attrs, DotAttr.edge_attrs) Graph.t * GraphHierarchy.t`
     back into a `DotAst.graph`.

     Example: `let val g = DotParse.parse "digraph G { a -> b; }" val gh = DotGraph.toGraph g val g2 = DotGraph.fromAttrGraph {kind = DotAst.DigraphKind, strict = false, id = SOME (DotAst.Ident "G"), graphAttrs = DotAttr.defaultGraphAttrs} gh in length (#stmts g2) >= 3 end` *)
  val fromAttrGraph : {
    kind : DotAst.graph_kind,
    strict : bool,
    id : DotAst.id option,
    graphAttrs : DotAttr.graph_attrs
  } -> (DotAttr.node_attrs, DotAttr.edge_attrs) Graph.t * GraphHierarchy.t -> DotAst.graph
end
