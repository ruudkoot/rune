# signature GRAPH_TRAVERSE

[Graph](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **GRAPH_TRAVERSE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 39 of 39 entries documented |
| Tests | not listed |
| Source | [lib/graph/graph\_traverse\_sig.sml](../../../../lib/graph/graph_traverse_sig.sml) |

## Synopsis

```sml
signature GRAPH_TRAVERSE
structure GraphTraverse :> GRAPH_TRAVERSE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GraphTraverse`](../str/GraphTraverse.md) | Iterative graph traversals, topological ordering, connectivity, BC/SPQR decomposition, Lengauer-Tarjan dominators, O(1) LCA, Eulerian trails, and FAS. | [lib/graph/graph\_traverse.sml](../../../../lib/graph/graph_traverse.sml) |

Iterative graph traversals, topological ordering, connectivity, BC/SPQR
decomposition, Lengauer-Tarjan dominators, O(1) LCA, Eulerian trails, and FAS.

## Interface

<pre>
signature GRAPH_TRAVERSE =
sig
  type <a href="#type-node_id">node_id</a> = GraphCsr.node_id
  type <a href="#type-edge_id">edge_id</a> = GraphCsr.edge_id
  type <a href="#type-bfs_visitor">bfs_visitor</a> = {
    <a href="#fld-bfs_visitor.discoververtex">discoverVertex</a> : node_id -&gt; unit,
    <a href="#fld-bfs_visitor.examineedge">examineEdge</a> : node_id * node_id * edge_id -&gt; unit,
    <a href="#fld-bfs_visitor.treeedge">treeEdge</a> : node_id * node_id * edge_id -&gt; unit,
    <a href="#fld-bfs_visitor.nontreeedge">nonTreeEdge</a> : node_id * node_id * edge_id -&gt; unit,
    <a href="#fld-bfs_visitor.finishvertex">finishVertex</a> : node_id -&gt; unit
  }
  type <a href="#type-dfs_visitor">dfs_visitor</a> = {
    <a href="#fld-dfs_visitor.discoververtex">discoverVertex</a> : node_id -&gt; unit,
    <a href="#fld-dfs_visitor.examineedge">examineEdge</a> : node_id * node_id * edge_id -&gt; unit,
    <a href="#fld-dfs_visitor.treeedge">treeEdge</a> : node_id * node_id * edge_id -&gt; unit,
    <a href="#fld-dfs_visitor.backedge">backEdge</a> : node_id * node_id * edge_id -&gt; unit,
    <a href="#fld-dfs_visitor.forwardorcrossedge">forwardOrCrossEdge</a> : node_id * node_id * edge_id -&gt; unit,
    <a href="#fld-dfs_visitor.finishvertex">finishVertex</a> : node_id -&gt; unit
  }
  datatype <a href="#type-topo_result">topo_result</a> =
      <a href="#con-topoorder">TopoOrder</a> of node_id list
    | <a href="#con-topocycle">TopoCycle</a> of {<a href="#fld-topocycle.nodes">nodes</a> : node_id list, <a href="#fld-topocycle.edges">edges</a> : edge_id list}
  type <a href="#type-component_result">component_result</a> = {
    <a href="#fld-component_result.count">count</a> : int,
    <a href="#fld-component_result.componentof">componentOf</a> : int vector,
    <a href="#fld-component_result.components">components</a> : node_id list vector
  }
  datatype <a href="#type-bc_node">bc_node</a> =
      <a href="#con-blocknode">BlockNode</a> of int
    | <a href="#con-cutnode">CutNode</a> of node_id
  type <a href="#type-bc_tree">bc_tree</a> = {
    <a href="#fld-bc_tree.articulationpoints">articulationPoints</a> : node_id list,
    <a href="#fld-bc_tree.bridges">bridges</a> : edge_id list,
    <a href="#fld-bc_tree.blocks">blocks</a> : {nodes : node_id list, edges : edge_id list} vector,
    <a href="#fld-bc_tree.isarticulation">isArticulation</a> : bool vector,
    <a href="#fld-bc_tree.treenodes">treeNodes</a> : bc_node vector,
    <a href="#fld-bc_tree.treeedges">treeEdges</a> : (int * int) list
  }
  datatype <a href="#type-spqr_kind">spqr_kind</a> =
      <a href="#con-snode">SNode</a>
    | <a href="#con-pnode">PNode</a>
    | <a href="#con-qnode">QNode</a>
    | <a href="#con-rnode">RNode</a>
  datatype <a href="#type-skeleton_edge">skeleton_edge</a> =
      <a href="#con-realedge">RealEdge</a> of {<a href="#fld-realedge.edge">edge</a> : edge_id, <a href="#fld-realedge.src">src</a> : node_id, <a href="#fld-realedge.dst">dst</a> : node_id}
    | <a href="#con-virtualedge">VirtualEdge</a> of {<a href="#fld-virtualedge.target">target</a> : int, <a href="#fld-virtualedge.src">src</a> : node_id, <a href="#fld-virtualedge.dst">dst</a> : node_id, <a href="#fld-virtualedge.realedge">realEdge</a> : edge_id option}
  type <a href="#type-spqr_node">spqr_node</a> = {
    <a href="#fld-spqr_node.kind">kind</a> : spqr_kind,
    <a href="#fld-spqr_node.nodes">nodes</a> : node_id list,
    <a href="#fld-spqr_node.edges">edges</a> : skeleton_edge list
  }
  type <a href="#type-spqr_tree">spqr_tree</a> = {
    <a href="#fld-spqr_tree.treenodes">treeNodes</a> : spqr_node vector,
    <a href="#fld-spqr_tree.treeedges">treeEdges</a> : (int * int) list
  }
  type <a href="#type-dom_tree">dom_tree</a> = {
    <a href="#fld-dom_tree.root">root</a> : node_id,
    <a href="#fld-dom_tree.idom">idom</a> : node_id option vector,
    <a href="#fld-dom_tree.reachable">reachable</a> : bool vector,
    <a href="#fld-dom_tree.domchildren">domChildren</a> : node_id list vector,
    <a href="#fld-dom_tree.frontier">frontier</a> : node_id list vector
  }
  type <a href="#type-lca_table">lca_table</a>
  datatype <a href="#type-fas_algorithm">fas_algorithm</a> =
      <a href="#con-faseadeslinsmyth">FasEadesLinSmyth</a>
    | <a href="#con-fasbergershor">FasBergerShor</a>
  val <a href="#val-defaultbfsvisitor">defaultBfsVisitor</a> : bfs_visitor
  val <a href="#val-defaultdfsvisitor">defaultDfsVisitor</a> : dfs_visitor
  val <a href="#val-bfsvisit">bfsVisit</a> : GraphCsr.view * node_id list * bfs_visitor -&gt; unit
  val <a href="#val-bfsvisitall">bfsVisitAll</a> : GraphCsr.view * bfs_visitor -&gt; unit
  val <a href="#val-dfsvisit">dfsVisit</a> : GraphCsr.view * node_id list * dfs_visitor -&gt; unit
  val <a href="#val-dfsvisitall">dfsVisitAll</a> : GraphCsr.view * dfs_visitor -&gt; unit
  val <a href="#val-bidirbfs">bidirBfs</a> : GraphCsr.view * node_id * node_id -&gt; {<a href="#fld-bidirbfs.nodes">nodes</a> : node_id list, <a href="#fld-bidirbfs.edges">edges</a> : edge_id list} option
  val <a href="#val-toposort">topoSort</a> : GraphCsr.view -&gt; topo_result
  val <a href="#val-toposortdfs">topoSortDfs</a> : GraphCsr.view -&gt; topo_result
  val <a href="#val-scctarjan">sccTarjan</a> : GraphCsr.view -&gt; component_result
  val <a href="#val-scckosaraju">sccKosaraju</a> : GraphCsr.view -&gt; component_result
  val <a href="#val-wcc">wcc</a> : GraphCsr.view -&gt; component_result
  val <a href="#val-twoedgeconnected">twoEdgeConnected</a> : GraphCsr.view -&gt; {<a href="#fld-twoedgeconnected.bridges">bridges</a> : edge_id list, <a href="#fld-twoedgeconnected.components">components</a> : component_result}
  val <a href="#val-bctree">bcTree</a> : GraphCsr.view -&gt; bc_tree
  val <a href="#val-spqrtree">spqrTree</a> : GraphCsr.view -&gt; spqr_tree list
  val <a href="#val-dominators">dominators</a> : GraphCsr.view * node_id -&gt; dom_tree
  val <a href="#val-dominates">dominates</a> : dom_tree * node_id * node_id -&gt; bool
  val <a href="#val-lcainit">lcaInit</a> : GraphCsr.view * node_id -&gt; lca_table
  val <a href="#val-lcafromdomtree">lcaFromDomTree</a> : dom_tree -&gt; lca_table
  val <a href="#val-lcaquery">lcaQuery</a> : lca_table * node_id * node_id -&gt; node_id option
  val <a href="#val-lcadepth">lcaDepth</a> : lca_table * node_id -&gt; int option
  val <a href="#val-euleriancircuit">eulerianCircuit</a> : GraphCsr.view -&gt; {<a href="#fld-euleriancircuit.nodes">nodes</a> : node_id list, <a href="#fld-euleriancircuit.edges">edges</a> : edge_id list} option
  val <a href="#val-euleriantrail">eulerianTrail</a> : GraphCsr.view -&gt; {<a href="#fld-euleriantrail.nodes">nodes</a> : node_id list, <a href="#fld-euleriantrail.edges">edges</a> : edge_id list} option
  val <a href="#val-feedbackarcset">feedbackArcSet</a> : fas_algorithm -&gt; GraphCsr.view -&gt; {<a href="#fld-feedbackarcset.order">order</a> : node_id list, <a href="#fld-feedbackarcset.removededges">removedEdges</a> : edge_id list}
end
</pre>

### <a name="type-node_id"></a>`node_id`

```sml
type node_id = GraphCsr.node_id
```

Dense 0-based vertex identifier shared with [`GraphCsr`](../str/GraphCsr.md).

### <a name="type-edge_id"></a>`edge_id`

```sml
type edge_id = GraphCsr.edge_id
```

Dense 0-based edge identifier shared with [`GraphCsr`](../str/GraphCsr.md).

### <a name="type-bfs_visitor"></a>`bfs_visitor`

```sml
type bfs_visitor = {
  discoverVertex : node_id -> unit,
  examineEdge : node_id * node_id * edge_id -> unit,
  treeEdge : node_id * node_id * edge_id -> unit,
  nonTreeEdge : node_id * node_id * edge_id -> unit,
  finishVertex : node_id -> unit
}
```

BGL-style callbacks invoked during iterative breadth-first search.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bfs_visitor.discoververtex"></a>`discoverVertex` | `node_id -> unit` | Called when a vertex is first discovered. |
| <a name="fld-bfs_visitor.examineedge"></a>`examineEdge` | `node_id * node_id * edge_id -> unit` | Called on every traversed incidence `(u, v, e)`. |
| <a name="fld-bfs_visitor.treeedge"></a>`treeEdge` | `node_id * node_id * edge_id -> unit` | Called when `(u, v, e)` discovers `v`. |
| <a name="fld-bfs_visitor.nontreeedge"></a>`nonTreeEdge` | `node_id * node_id * edge_id -> unit` | Called when `v` was already discovered. |
| <a name="fld-bfs_visitor.finishvertex"></a>`finishVertex` | `node_id -> unit` | Called after all out-edges of `u` are examined. |

### <a name="type-dfs_visitor"></a>`dfs_visitor`

```sml
type dfs_visitor = {
  discoverVertex : node_id -> unit,
  examineEdge : node_id * node_id * edge_id -> unit,
  treeEdge : node_id * node_id * edge_id -> unit,
  backEdge : node_id * node_id * edge_id -> unit,
  forwardOrCrossEdge : node_id * node_id * edge_id -> unit,
  finishVertex : node_id -> unit
}
```

BGL-style callbacks invoked during iterative depth-first search.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dfs_visitor.discoververtex"></a>`discoverVertex` | `node_id -> unit` | Called when a vertex is first entered. |
| <a name="fld-dfs_visitor.examineedge"></a>`examineEdge` | `node_id * node_id * edge_id -> unit` | Called on every traversed incidence `(u, v, e)`. |
| <a name="fld-dfs_visitor.treeedge"></a>`treeEdge` | `node_id * node_id * edge_id -> unit` | Called when `(u, v, e)` enters an unvisited `v`. |
| <a name="fld-dfs_visitor.backedge"></a>`backEdge` | `node_id * node_id * edge_id -> unit` | Called when `v` is currently active on the stack. |
| <a name="fld-dfs_visitor.forwardorcrossedge"></a>`forwardOrCrossEdge` | `node_id * node_id * edge_id -> unit` | Called when `v` is already finished. |
| <a name="fld-dfs_visitor.finishvertex"></a>`finishVertex` | `node_id -> unit` | Called when leaving a vertex. |

### <a name="type-topo_result"></a>`topo_result`

```sml
datatype topo_result =
    TopoOrder of node_id list
  | TopoCycle of {nodes : node_id list, edges : edge_id list}
```

Result of a topological ordering attempt on a directed view.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-topoorder"></a>`TopoOrder` | `node_id list` | Dependency-respecting vertex order. |
| <a name="con-topocycle"></a>`TopoCycle` | `{nodes : node_id list, edges : edge_id list}` | Witness directed cycle. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-topocycle.nodes"></a>`nodes` | `node_id list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-topocycle.edges"></a>`edges` | `edge_id list` |  |

### <a name="type-component_result"></a>`component_result`

```sml
type component_result = {
  count : int,
  componentOf : int vector,
  components : node_id list vector
}
```

Vertex partition produced by connected-component decompositions.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-component_result.count"></a>`count` | `int` | Number of components `0 .. count - 1`. |
| <a name="fld-component_result.componentof"></a>`componentOf` | `int vector` | Component index per vertex (`~1` if filtered out). |
| <a name="fld-component_result.components"></a>`components` | `node_id list vector` | Sorted vertex lists indexed by component id. |

### <a name="type-bc_node"></a>`bc_node`

```sml
datatype bc_node =
    BlockNode of int
  | CutNode of node_id
```

Node kind in a block-cut tree.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-blocknode"></a>`BlockNode` | `int` | Biconnected block indexed into `#blocks`. |
| <a name="con-cutnode"></a>`CutNode` | `node_id` | Articulation point connecting multiple blocks. |

### <a name="type-bc_tree"></a>`bc_tree`

```sml
type bc_tree = {
  articulationPoints : node_id list,
  bridges : edge_id list,
  blocks : {nodes : node_id list, edges : edge_id list} vector,
  isArticulation : bool vector,
  treeNodes : bc_node vector,
  treeEdges : (int * int) list
}
```

Biconnected components, articulation points, bridges, and block-cut tree.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bc_tree.articulationpoints"></a>`articulationPoints` | `node_id list` | Sorted cut vertices. |
| <a name="fld-bc_tree.bridges"></a>`bridges` | `edge_id list` | Sorted bridge edge ids. |
| <a name="fld-bc_tree.blocks"></a>`blocks` | `{nodes : node_id list, edges : edge_id list} vector` | Maximal biconnected blocks. |
| <a name="fld-bc_tree.isarticulation"></a>`isArticulation` | `bool vector` | Dense cut-vertex indicator. |
| <a name="fld-bc_tree.treenodes"></a>`treeNodes` | `bc_node vector` | Vertices of the block-cut forest. |
| <a name="fld-bc_tree.treeedges"></a>`treeEdges` | `(int * int) list` | Undirected edges indexing `treeNodes`. |

### <a name="type-spqr_kind"></a>`spqr_kind`

```sml
datatype spqr_kind =
    SNode
  | PNode
  | QNode
  | RNode
```

Node classification in a Gutwenger-Mutzel SPQR triconnected decomposition tree.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-snode"></a>`SNode` |  | Series node: simple cycle skeleton of length \>= 3. |
| <a name="con-pnode"></a>`PNode` |  | Parallel node: dipole skeleton with \>= 3 (or 2) parallel edges. |
| <a name="con-qnode"></a>`QNode` |  | Leaf node representing a single real graph edge. |
| <a name="con-rnode"></a>`RNode` |  | Rigid node: simple 3-connected skeleton graph. |

### <a name="type-skeleton_edge"></a>`skeleton_edge`

```sml
datatype skeleton_edge =
    RealEdge of {edge : edge_id, src : node_id, dst : node_id}
  | VirtualEdge of {target : int, src : node_id, dst : node_id, realEdge : edge_id option}
```

An edge inside an SPQR skeleton graph, referencing either a real edge or a virtual tree link.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-realedge"></a>`RealEdge` | `{edge : edge_id, src : node_id, dst : node_id}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-realedge.edge"></a>`edge` | `edge_id` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-realedge.src"></a>`src` | `node_id` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-realedge.dst"></a>`dst` | `node_id` |  |
| <a name="con-virtualedge"></a>`VirtualEdge` | `{target : int, src : node_id, dst : node_id, realEdge : edge_id option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-virtualedge.target"></a>`target` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-virtualedge.src"></a>`src` | `node_id` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-virtualedge.dst"></a>`dst` | `node_id` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-virtualedge.realedge"></a>`realEdge` | `edge_id option` |  |

### <a name="type-spqr_node"></a>`spqr_node`

```sml
type spqr_node = {
  kind : spqr_kind,
  nodes : node_id list,
  edges : skeleton_edge list
}
```

A single node and its skeleton multigraph inside an SPQR tree.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-spqr_node.kind"></a>`kind` | `spqr_kind` | Classification `SNode \| PNode \| QNode \| RNode`. |
| <a name="fld-spqr_node.nodes"></a>`nodes` | `node_id list` | Sorted vertices appearing in this skeleton. |
| <a name="fld-spqr_node.edges"></a>`edges` | `skeleton_edge list` | Real and virtual edges of this skeleton. |

### <a name="type-spqr_tree"></a>`spqr_tree`

```sml
type spqr_tree = {
  treeNodes : spqr_node vector,
  treeEdges : (int * int) list
}
```

SPQR tree decomposition for a single biconnected component.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-spqr_tree.treenodes"></a>`treeNodes` | `spqr_node vector` | SPQR tree nodes indexed `0 .. n - 1`. |
| <a name="fld-spqr_tree.treeedges"></a>`treeEdges` | `(int * int) list` | Undirected tree edges between SPQR nodes. |

### <a name="type-dom_tree"></a>`dom_tree`

```sml
type dom_tree = {
  root : node_id,
  idom : node_id option vector,
  reachable : bool vector,
  domChildren : node_id list vector,
  frontier : node_id list vector
}
```

Lengauer-Tarjan dominator tree and dominance frontiers from a root vertex.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dom_tree.root"></a>`root` | `node_id` | Entry vertex from which dominators are computed. |
| <a name="fld-dom_tree.idom"></a>`idom` | `node_id option vector` | Immediate dominator (`NONE` at root and unreachable vertices). |
| <a name="fld-dom_tree.reachable"></a>`reachable` | `bool vector` | Reachability indicator from `root`. |
| <a name="fld-dom_tree.domchildren"></a>`domChildren` | `node_id list vector` | Children of each vertex in the dominator tree. |
| <a name="fld-dom_tree.frontier"></a>`frontier` | `node_id list vector` | Sorted dominance frontier `DF(u)` for each vertex. |

### <a name="type-lca_table"></a>`lca_table`

```sml
type lca_table
```

Precomputed Euler-tour sparse-table structure for O(1) lowest common ancestor queries.

### <a name="type-fas_algorithm"></a>`fas_algorithm`

```sml
datatype fas_algorithm =
    FasEadesLinSmyth
  | FasBergerShor
```

Heuristic selection for the minimum feedback arc set problem.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-faseadeslinsmyth"></a>`FasEadesLinSmyth` |  | Eades-Lin-Smyth O(V + E) greedy degree-difference ordering. |
| <a name="con-fasbergershor"></a>`FasBergerShor` |  | Berger-Shor O(V + E) local-majority vertex ordering. |

### <a name="val-defaultbfsvisitor"></a>`defaultBfsVisitor`

```sml
val defaultBfsVisitor : bfs_visitor
```

A no-op BFS visitor whose callbacks can be selectively overridden.

### <a name="val-defaultdfsvisitor"></a>`defaultDfsVisitor`

```sml
val defaultDfsVisitor : dfs_visitor
```

A no-op DFS visitor whose callbacks can be selectively overridden.

### <a name="val-bfsvisit"></a>`bfsVisit`

```sml
val bfsVisit : GraphCsr.view * node_id list * bfs_visitor -> unit
```

`bfsVisit (vw, roots, vis)` runs iterative breadth-first search from `roots`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidNode` if any root is out of range.

**Example** `let val c = ref 0 val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Directed, nodeCount = 3, edges = [(0, 1), (1, 2)]} in bfsVisit (GraphCsr.fullView g, [0], {discoverVertex = fn _ => c := !c + 1, examineEdge = fn _ => (), treeEdge = fn _ => (), nonTreeEdge = fn _ => (), finishVertex = fn _ => ()}); !c = 3 end`

### <a name="val-bfsvisitall"></a>`bfsVisitAll`

```sml
val bfsVisitAll : GraphCsr.view * bfs_visitor -> unit
```

`bfsVisitAll (vw, vis)` runs iterative breadth-first search across all visible vertices.

### <a name="val-dfsvisit"></a>`dfsVisit`

```sml
val dfsVisit : GraphCsr.view * node_id list * dfs_visitor -> unit
```

`dfsVisit (vw, roots, vis)` runs iterative depth-first search from `roots`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidNode` if any root is out of range.

### <a name="val-dfsvisitall"></a>`dfsVisitAll`

```sml
val dfsVisitAll : GraphCsr.view * dfs_visitor -> unit
```

`dfsVisitAll (vw, vis)` runs iterative depth-first search across all visible vertices.

### <a name="val-bidirbfs"></a>`bidirBfs`

```sml
val bidirBfs : GraphCsr.view * node_id * node_id -> {nodes : node_id list, edges : edge_id list} option
```

`bidirBfs (vw, src, dst)` finds a shortest unweighted path from `src` to `dst` using bidirectional BFS.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidNode` if `src` or `dst` is out of range.

**Example** `case bidirBfs (GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Directed, nodeCount = 4, edges = [(0, 1), (1, 2), (2, 3), (0, 3)]}), 0, 3) of SOME {nodes, edges} => nodes = [0, 3] andalso edges = [3] | NONE => false`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bidirbfs.nodes"></a>`nodes` | `node_id list` |  |
| <a name="fld-bidirbfs.edges"></a>`edges` | `edge_id list` |  |

### <a name="val-toposort"></a>`topoSort`

```sml
val topoSort : GraphCsr.view -> topo_result
```

`topoSort vw` computes a deterministic min-index Kahn topological order or returns a witness cycle.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `vw` contains undirected edges.

**Example** `case topoSort (GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Directed, nodeCount = 3, edges = [(1, 0), (0, 2)]})) of TopoOrder ord => ord = [1, 0, 2] | TopoCycle _ => false`

### <a name="val-toposortdfs"></a>`topoSortDfs`

```sml
val topoSortDfs : GraphCsr.view -> topo_result
```

`topoSortDfs vw` computes a DFS topological order or returns a witness cycle.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `vw` contains undirected edges.

### <a name="val-scctarjan"></a>`sccTarjan`

```sml
val sccTarjan : GraphCsr.view -> component_result
```

`sccTarjan vw` computes strongly connected components iteratively in reverse topological order.

**Example** `#count (sccTarjan (GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Directed, nodeCount = 3, edges = [(0, 1), (1, 0), (1, 2)]}))) = 2`

### <a name="val-scckosaraju"></a>`sccKosaraju`

```sml
val sccKosaraju : GraphCsr.view -> component_result
```

`sccKosaraju vw` computes strongly connected components iteratively via two-pass DFS.

**Example** `#count (sccKosaraju (GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Directed, nodeCount = 3, edges = [(0, 1), (1, 0), (1, 2)]}))) = 2`

### <a name="val-wcc"></a>`wcc`

```sml
val wcc : GraphCsr.view -> component_result
```

`wcc vw` computes weakly connected components ignoring edge directionality.

**Example** `#count (wcc (GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Directed, nodeCount = 4, edges = [(0, 1), (2, 3)]}))) = 2`

### <a name="val-twoedgeconnected"></a>`twoEdgeConnected`

```sml
val twoEdgeConnected : GraphCsr.view -> {bridges : edge_id list, components : component_result}
```

`twoEdgeConnected vw` finds all bridges and 2-edge-connected components iteratively.

**Example** `let val r = twoEdgeConnected (GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (1, 2), (2, 0), (2, 3)]})) in #bridges r = [3] andalso #count (#components r) = 2 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-twoedgeconnected.bridges"></a>`bridges` | `edge_id list` |  |
| <a name="fld-twoedgeconnected.components"></a>`components` | `component_result` |  |

### <a name="val-bctree"></a>`bcTree`

```sml
val bcTree : GraphCsr.view -> bc_tree
```

`bcTree vw` computes articulation points, bridges, biconnected blocks, and the block-cut forest.

**Example** `let val bc = bcTree (GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 3, edges = [(0, 1), (1, 2)]})) in #articulationPoints bc = [1] andalso Vector.length (#blocks bc) = 2 end`

### <a name="val-spqrtree"></a>`spqrTree`

```sml
val spqrTree : GraphCsr.view -> spqr_tree list
```

`spqrTree vw` computes the Gutwenger-Mutzel SPQR decomposition for each biconnected block.

**Example** `let val trees = spqrTree (GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (1, 2), (2, 3), (3, 0), (0, 2), (1, 3)]})) in length trees = 1 andalso Vector.length (#treeNodes (hd trees)) = 7 end`

### <a name="val-dominators"></a>`dominators`

```sml
val dominators : GraphCsr.view * node_id -> dom_tree
```

`dominators (vw, root)` computes the Lengauer-Tarjan immediate dominator tree and dominance frontiers.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidNode` if `root` is out of range or filtered out.

**Example** `let val dt = dominators (GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Directed, nodeCount = 4, edges = [(0, 1), (0, 2), (1, 3), (2, 3)]}), 0) in Vector.sub (#idom dt, 3) = SOME 0 end`

### <a name="val-dominates"></a>`dominates`

```sml
val dominates : dom_tree * node_id * node_id -> bool
```

`dominates (dt, u, v)` is `true` iff `u` dominates `v` in `dt` (`u` lies on all root-to-`v` paths).

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidNode` if `u` or `v` is out of range.

### <a name="val-lcainit"></a>`lcaInit`

```sml
val lcaInit : GraphCsr.view * node_id -> lca_table
```

`lcaInit (vw, root)` builds an O(1)-query Euler-tour sparse-table LCA structure rooted at `root`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) on invalid `root` or if the reachable subgraph from `root` contains a cycle.

**Example** `let val t = lcaInit (GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Directed, nodeCount = 4, edges = [(0, 1), (0, 2), (1, 3)]}), 0) in lcaQuery (t, 3, 2) = SOME 0 end`

### <a name="val-lcafromdomtree"></a>`lcaFromDomTree`

```sml
val lcaFromDomTree : dom_tree -> lca_table
```

`lcaFromDomTree dt` builds an O(1)-query LCA structure over the dominator tree `dt`.

### <a name="val-lcaquery"></a>`lcaQuery`

```sml
val lcaQuery : lca_table * node_id * node_id -> node_id option
```

`lcaQuery (tbl, u, v)` returns `SOME w` for the lowest common ancestor of `u` and `v`, or `NONE` if unreachable.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidNode` if `u` or `v` is out of range.

### <a name="val-lcadepth"></a>`lcaDepth`

```sml
val lcaDepth : lca_table * node_id -> int option
```

`lcaDepth (tbl, u)` returns `SOME d` for the depth of `u` from the LCA root, or `NONE` if unreachable.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidNode` if `u` is out of range.

### <a name="val-euleriancircuit"></a>`eulerianCircuit`

```sml
val eulerianCircuit : GraphCsr.view -> {nodes : node_id list, edges : edge_id list} option
```

`eulerianCircuit vw` finds an iterative Hierholzer Eulerian circuit traversing every visible edge once.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if visible directed and undirected edges are mixed.

**Example** `case eulerianCircuit (GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Directed, nodeCount = 3, edges = [(0, 1), (1, 2), (2, 0)]})) of SOME {edges, ...} => length edges = 3 | NONE => false`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-euleriancircuit.nodes"></a>`nodes` | `node_id list` |  |
| <a name="fld-euleriancircuit.edges"></a>`edges` | `edge_id list` |  |

### <a name="val-euleriantrail"></a>`eulerianTrail`

```sml
val eulerianTrail : GraphCsr.view -> {nodes : node_id list, edges : edge_id list} option
```

`eulerianTrail vw` finds an iterative Hierholzer Eulerian trail traversing every visible edge once.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if visible directed and undirected edges are mixed.

**Example** `case eulerianTrail (GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Directed, nodeCount = 3, edges = [(0, 1), (1, 2)]})) of SOME {nodes, edges} => nodes = [0, 1, 2] andalso edges = [0, 1] | NONE => false`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-euleriantrail.nodes"></a>`nodes` | `node_id list` |  |
| <a name="fld-euleriantrail.edges"></a>`edges` | `edge_id list` |  |

### <a name="val-feedbackarcset"></a>`feedbackArcSet`

```sml
val feedbackArcSet : fas_algorithm -> GraphCsr.view -> {order : node_id list, removedEdges : edge_id list}
```

`feedbackArcSet alg vw` computes a linear ordering and a feedback arc set whose removal makes `vw` acyclic.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `vw` contains undirected edges.

**Example** `length (#removedEdges (feedbackArcSet FasEadesLinSmyth (GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Directed, nodeCount = 3, edges = [(0, 1), (1, 2), (2, 0)]})))) = 1`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-feedbackarcset.order"></a>`order` | `node_id list` |  |
| <a name="fld-feedbackarcset.removededges"></a>`removedEdges` | `edge_id list` |  |

---

<sub>Generated by runedoc from lib/graph/graph\_traverse\_sig.sml; do not edit.</sub>
