(* Iterative graph traversals, topological ordering, connectivity, BC/SPQR
   decomposition, Lengauer-Tarjan dominators, O(1) LCA, Eulerian trails, and FAS.

   Area: Mathematics, time, and finance *)
signature GRAPH_TRAVERSE =
sig
  (* Dense 0-based vertex identifier shared with `GraphCsr`. *)
  type node_id = GraphCsr.node_id

  (* Dense 0-based edge identifier shared with `GraphCsr`. *)
  type edge_id = GraphCsr.edge_id

  (* BGL-style callbacks invoked during iterative breadth-first search. *)
  type bfs_visitor = {
    discoverVertex : node_id -> unit,                   (* Called when a vertex is first discovered. *)
    examineEdge : node_id * node_id * edge_id -> unit,  (* Called on every traversed incidence `(u, v, e)`. *)
    treeEdge : node_id * node_id * edge_id -> unit,     (* Called when `(u, v, e)` discovers `v`. *)
    nonTreeEdge : node_id * node_id * edge_id -> unit,  (* Called when `v` was already discovered. *)
    finishVertex : node_id -> unit                      (* Called after all out-edges of `u` are examined. *)
  }

  (* BGL-style callbacks invoked during iterative depth-first search. *)
  type dfs_visitor = {
    discoverVertex : node_id -> unit,                        (* Called when a vertex is first entered. *)
    examineEdge : node_id * node_id * edge_id -> unit,       (* Called on every traversed incidence `(u, v, e)`. *)
    treeEdge : node_id * node_id * edge_id -> unit,          (* Called when `(u, v, e)` enters an unvisited `v`. *)
    backEdge : node_id * node_id * edge_id -> unit,          (* Called when `v` is currently active on the stack. *)
    forwardOrCrossEdge : node_id * node_id * edge_id -> unit,(* Called when `v` is already finished. *)
    finishVertex : node_id -> unit                           (* Called when leaving a vertex. *)
  }

  (* Result of a topological ordering attempt on a directed view. *)
  datatype topo_result =
      TopoOrder of node_id list                              (* Dependency-respecting vertex order. *)
    | TopoCycle of {nodes : node_id list, edges : edge_id list} (* Witness directed cycle. *)

  (* Vertex partition produced by connected-component decompositions. *)
  type component_result = {
    count : int,                     (* Number of components `0 .. count - 1`. *)
    componentOf : int vector,        (* Component index per vertex (`~1` if filtered out). *)
    components : node_id list vector (* Sorted vertex lists indexed by component id. *)
  }

  (* Node kind in a block-cut tree. *)
  datatype bc_node =
      BlockNode of int               (* Biconnected block indexed into `#blocks`. *)
    | CutNode of node_id             (* Articulation point connecting multiple blocks. *)

  (* Biconnected components, articulation points, bridges, and block-cut tree. *)
  type bc_tree = {
    articulationPoints : node_id list,                         (* Sorted cut vertices. *)
    bridges : edge_id list,                                    (* Sorted bridge edge ids. *)
    blocks : {nodes : node_id list, edges : edge_id list} vector, (* Maximal biconnected blocks. *)
    isArticulation : bool vector,                              (* Dense cut-vertex indicator. *)
    treeNodes : bc_node vector,                                (* Vertices of the block-cut forest. *)
    treeEdges : (int * int) list                               (* Undirected edges indexing `treeNodes`. *)
  }

  (* Node classification in a Gutwenger-Mutzel SPQR triconnected decomposition tree. *)
  datatype spqr_kind =
      SNode  (* Series node: simple cycle skeleton of length >= 3. *)
    | PNode  (* Parallel node: dipole skeleton with >= 3 (or 2) parallel edges. *)
    | QNode  (* Leaf node representing a single real graph edge. *)
    | RNode  (* Rigid node: simple 3-connected skeleton graph. *)

  (* An edge inside an SPQR skeleton graph, referencing either a real edge or a virtual tree link. *)
  datatype skeleton_edge =
      RealEdge of {edge : edge_id, src : node_id, dst : node_id}
    | VirtualEdge of {target : int, src : node_id, dst : node_id, realEdge : edge_id option}

  (* A single node and its skeleton multigraph inside an SPQR tree. *)
  type spqr_node = {
    kind : spqr_kind,                (* Classification `SNode | PNode | QNode | RNode`. *)
    nodes : node_id list,            (* Sorted vertices appearing in this skeleton. *)
    edges : skeleton_edge list       (* Real and virtual edges of this skeleton. *)
  }

  (* SPQR tree decomposition for a single biconnected component. *)
  type spqr_tree = {
    treeNodes : spqr_node vector,    (* SPQR tree nodes indexed `0 .. n - 1`. *)
    treeEdges : (int * int) list     (* Undirected tree edges between SPQR nodes. *)
  }

  (* Lengauer-Tarjan dominator tree and dominance frontiers from a root vertex. *)
  type dom_tree = {
    root : node_id,                  (* Entry vertex from which dominators are computed. *)
    idom : node_id option vector,    (* Immediate dominator (`NONE` at root and unreachable vertices). *)
    reachable : bool vector,         (* Reachability indicator from `root`. *)
    domChildren : node_id list vector, (* Children of each vertex in the dominator tree. *)
    frontier : node_id list vector   (* Sorted dominance frontier `DF(u)` for each vertex. *)
  }

  (* Precomputed Euler-tour sparse-table structure for O(1) lowest common ancestor queries. *)
  type lca_table

  (* Heuristic selection for the minimum feedback arc set problem. *)
  datatype fas_algorithm =
      FasEadesLinSmyth  (* Eades-Lin-Smyth O(V + E) greedy degree-difference ordering. *)
    | FasBergerShor     (* Berger-Shor O(V + E) local-majority vertex ordering. *)

  (* A no-op BFS visitor whose callbacks can be selectively overridden. *)
  val defaultBfsVisitor : bfs_visitor

  (* A no-op DFS visitor whose callbacks can be selectively overridden. *)
  val defaultDfsVisitor : dfs_visitor

  (* `bfsVisit (vw, roots, vis)` runs iterative breadth-first search from `roots`.

     Raises: `GraphError.GraphError` with `InvalidNode` if any root is out of range.

     Example: `let val c = ref 0 val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Directed, nodeCount = 3, edges = [(0, 1), (1, 2)]} in bfsVisit (GraphCsr.fullView g, [0], {discoverVertex = fn _ => c := !c + 1, examineEdge = fn _ => (), treeEdge = fn _ => (), nonTreeEdge = fn _ => (), finishVertex = fn _ => ()}); !c = 3 end` *)
  val bfsVisit : GraphCsr.view * node_id list * bfs_visitor -> unit

  (* `bfsVisitAll (vw, vis)` runs iterative breadth-first search across all visible vertices. *)
  val bfsVisitAll : GraphCsr.view * bfs_visitor -> unit

  (* `dfsVisit (vw, roots, vis)` runs iterative depth-first search from `roots`.

     Raises: `GraphError.GraphError` with `InvalidNode` if any root is out of range. *)
  val dfsVisit : GraphCsr.view * node_id list * dfs_visitor -> unit

  (* `dfsVisitAll (vw, vis)` runs iterative depth-first search across all visible vertices. *)
  val dfsVisitAll : GraphCsr.view * dfs_visitor -> unit

  (* `bidirBfs (vw, src, dst)` finds a shortest unweighted path from `src` to `dst` using bidirectional BFS.

     Raises: `GraphError.GraphError` with `InvalidNode` if `src` or `dst` is out of range.

     Example: `case bidirBfs (GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Directed, nodeCount = 4, edges = [(0, 1), (1, 2), (2, 3), (0, 3)]}), 0, 3) of SOME {nodes, edges} => nodes = [0, 3] andalso edges = [3] | NONE => false` *)
  val bidirBfs : GraphCsr.view * node_id * node_id -> {nodes : node_id list, edges : edge_id list} option

  (* `topoSort vw` computes a deterministic min-index Kahn topological order or returns a witness cycle.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `vw` contains undirected edges.

     Example: `case topoSort (GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Directed, nodeCount = 3, edges = [(1, 0), (0, 2)]})) of TopoOrder ord => ord = [1, 0, 2] | TopoCycle _ => false` *)
  val topoSort : GraphCsr.view -> topo_result

  (* `topoSortDfs vw` computes a DFS topological order or returns a witness cycle.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `vw` contains undirected edges. *)
  val topoSortDfs : GraphCsr.view -> topo_result

  (* `sccTarjan vw` computes strongly connected components iteratively in reverse topological order.

     Example: `#count (sccTarjan (GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Directed, nodeCount = 3, edges = [(0, 1), (1, 0), (1, 2)]}))) = 2` *)
  val sccTarjan : GraphCsr.view -> component_result

  (* `sccKosaraju vw` computes strongly connected components iteratively via two-pass DFS.

     Example: `#count (sccKosaraju (GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Directed, nodeCount = 3, edges = [(0, 1), (1, 0), (1, 2)]}))) = 2` *)
  val sccKosaraju : GraphCsr.view -> component_result

  (* `wcc vw` computes weakly connected components ignoring edge directionality.

     Example: `#count (wcc (GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Directed, nodeCount = 4, edges = [(0, 1), (2, 3)]}))) = 2` *)
  val wcc : GraphCsr.view -> component_result

  (* `twoEdgeConnected vw` finds all bridges and 2-edge-connected components iteratively.

     Example: `let val r = twoEdgeConnected (GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (1, 2), (2, 0), (2, 3)]})) in #bridges r = [3] andalso #count (#components r) = 2 end` *)
  val twoEdgeConnected : GraphCsr.view -> {bridges : edge_id list, components : component_result}

  (* `bcTree vw` computes articulation points, bridges, biconnected blocks, and the block-cut forest.

     Example: `let val bc = bcTree (GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 3, edges = [(0, 1), (1, 2)]})) in #articulationPoints bc = [1] andalso Vector.length (#blocks bc) = 2 end` *)
  val bcTree : GraphCsr.view -> bc_tree

  (* `spqrTree vw` computes the Gutwenger-Mutzel SPQR decomposition for each biconnected block.

     Example: `let val trees = spqrTree (GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (1, 2), (2, 3), (3, 0), (0, 2), (1, 3)]})) in length trees = 1 andalso Vector.length (#treeNodes (hd trees)) = 7 end` *)
  val spqrTree : GraphCsr.view -> spqr_tree list

  (* `dominators (vw, root)` computes the Lengauer-Tarjan immediate dominator tree and dominance frontiers.

     Raises: `GraphError.GraphError` with `InvalidNode` if `root` is out of range or filtered out.

     Example: `let val dt = dominators (GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Directed, nodeCount = 4, edges = [(0, 1), (0, 2), (1, 3), (2, 3)]}), 0) in Vector.sub (#idom dt, 3) = SOME 0 end` *)
  val dominators : GraphCsr.view * node_id -> dom_tree

  (* `dominates (dt, u, v)` is `true` iff `u` dominates `v` in `dt` (`u` lies on all root-to-`v` paths).

     Raises: `GraphError.GraphError` with `InvalidNode` if `u` or `v` is out of range. *)
  val dominates : dom_tree * node_id * node_id -> bool

  (* `lcaInit (vw, root)` builds an O(1)-query Euler-tour sparse-table LCA structure rooted at `root`.

     Raises: `GraphError.GraphError` on invalid `root` or if the reachable subgraph from `root` contains a cycle.

     Example: `let val t = lcaInit (GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Directed, nodeCount = 4, edges = [(0, 1), (0, 2), (1, 3)]}), 0) in lcaQuery (t, 3, 2) = SOME 0 end` *)
  val lcaInit : GraphCsr.view * node_id -> lca_table

  (* `lcaFromDomTree dt` builds an O(1)-query LCA structure over the dominator tree `dt`. *)
  val lcaFromDomTree : dom_tree -> lca_table

  (* `lcaQuery (tbl, u, v)` returns `SOME w` for the lowest common ancestor of `u` and `v`, or `NONE` if unreachable.

     Raises: `GraphError.GraphError` with `InvalidNode` if `u` or `v` is out of range. *)
  val lcaQuery : lca_table * node_id * node_id -> node_id option

  (* `lcaDepth (tbl, u)` returns `SOME d` for the depth of `u` from the LCA root, or `NONE` if unreachable.

     Raises: `GraphError.GraphError` with `InvalidNode` if `u` is out of range. *)
  val lcaDepth : lca_table * node_id -> int option

  (* `eulerianCircuit vw` finds an iterative Hierholzer Eulerian circuit traversing every visible edge once.

     Raises: `GraphError.GraphError` with `InvalidArgument` if visible directed and undirected edges are mixed.

     Example: `case eulerianCircuit (GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Directed, nodeCount = 3, edges = [(0, 1), (1, 2), (2, 0)]})) of SOME {edges, ...} => length edges = 3 | NONE => false` *)
  val eulerianCircuit : GraphCsr.view -> {nodes : node_id list, edges : edge_id list} option

  (* `eulerianTrail vw` finds an iterative Hierholzer Eulerian trail traversing every visible edge once.

     Raises: `GraphError.GraphError` with `InvalidArgument` if visible directed and undirected edges are mixed.

     Example: `case eulerianTrail (GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Directed, nodeCount = 3, edges = [(0, 1), (1, 2)]})) of SOME {nodes, edges} => nodes = [0, 1, 2] andalso edges = [0, 1] | NONE => false` *)
  val eulerianTrail : GraphCsr.view -> {nodes : node_id list, edges : edge_id list} option

  (* `feedbackArcSet alg vw` computes a linear ordering and a feedback arc set whose removal makes `vw` acyclic.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `vw` contains undirected edges.

     Example: `length (#removedEdges (feedbackArcSet FasEadesLinSmyth (GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Directed, nodeCount = 3, edges = [(0, 1), (1, 2), (2, 0)]})))) = 1` *)
  val feedbackArcSet : fas_algorithm -> GraphCsr.view -> {order : node_id list, removedEdges : edge_id list}
end
