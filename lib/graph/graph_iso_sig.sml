(* Graph isomorphism (VF2), Weisfeiler-Leman color refinement, and McKay
   nauty/Traces canonical labeling with Schreier-Sims automorphism groups.

   Area: Mathematics, time, and finance *)
signature GRAPH_ISO =
sig
  (* Dense 0-based vertex identifier shared with `GraphCsr`. *)
  type node_id = GraphCsr.node_id

  (* Dense 0-based edge identifier shared with `GraphCsr`. *)
  type edge_id = GraphCsr.edge_id

  (* Matching semantics for subgraph isomorphism (`vf2SubgraphIso`). *)
  datatype subgraph_mode =
      Induced      (* Preserves both edges and non-edges on the matched vertex image. *)
    | Monomorphic  (* Preserves pattern edges while allowing extra target edges. *)

  (* Optional vertex and edge compatibility predicates for VF2 matching. *)
  type match_predicates = {
    nodeMatch : (node_id * node_id -> bool) option,  (* Compatibility of `(patternNode, targetNode)`. *)
    edgeMatch : (edge_id * edge_id -> bool) option   (* Compatibility of `(patternEdge, targetEdge)`. *)
  }

  (* Configuration for VF2 isomorphism and subgraph isomorphism searches. *)
  type vf2_options = {
    limits : GraphLimits.limits,    (* Resource caps enforcing `maxIsoStates`. *)
    predicates : match_predicates,  (* Optional node and edge label predicates. *)
    maxMatches : int option         (* Optional limit on returned mappings (`NONE` for all). *)
  }

  (* Result of 1-WL color refinement (`wl1Hash`). *)
  type wl_result = {
    hash : Word64.word,                       (* Canonical 64-bit Weisfeiler-Leman graph hash. *)
    colors : int vector,                      (* Dense canonical color per vertex (`~1` if filtered). *)
    canonicalCounts : (Word64.word * int) list, (* Sorted `(colorSignature, multiplicity)` histogram. *)
    rounds : int                              (* Number of refinement rounds executed. *)
  }

  (* Result of McKay nauty-style canonical labeling and Schreier-Sims analysis. *)
  type nauty_result = {
    canonicalOrder : node_id vector,  (* Active vertices ordered by canonical relabeling `newIdx -> oldNode`. *)
    generators : int vector list,     (* Automorphism group generators indexed by vertex `0 .. n - 1`. *)
    groupSize : IntInf.int,           (* Exact automorphism group order `|Aut(G)|`. *)
    orbits : int vector               (* Minimum vertex id in each vertex's orbit (`~1` if filtered). *)
  }

  (* Default VF2 predicates permitting any vertex and edge pairing. *)
  val defaultMatchPredicates : match_predicates

  (* Default VF2 options using `GraphLimits.defaultLimits` and unbounded match count. *)
  val defaultVf2Options : vf2_options

  (* `vf2Iso opts (pat, tgt)` finds one exact graph isomorphism mapping `pat` onto `tgt`.

     Returns `NONE` if no isomorphism exists, or `SOME map` where `Vector.sub (map, u)` is the target vertex (`~1` if filtered).

     Raises: `GraphError.GraphError` with `LimitExceeded` if `maxIsoStates` is exceeded or `InvalidArgument` on invalid options.

     Example: `let val g1 = GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 3, edges = [(0, 1), (1, 2)]}) val g2 = GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 3, edges = [(2, 0), (0, 1)]}) in Option.isSome (vf2Iso defaultVf2Options (g1, g2)) end` *)
  val vf2Iso : vf2_options -> GraphCsr.view * GraphCsr.view -> node_id vector option

  (* `vf2AllIso opts (pat, tgt)` enumerates exact graph isomorphisms from `pat` onto `tgt` up to `maxMatches`.

     Raises: `GraphError.GraphError` with `LimitExceeded` if `maxIsoStates` is exceeded or `InvalidArgument` on invalid options. *)
  val vf2AllIso : vf2_options -> GraphCsr.view * GraphCsr.view -> node_id vector list

  (* `vf2SubgraphIso mode opts (pat, tgt)` enumerates subgraph isomorphisms of `pat` inside `tgt`.

     Raises: `GraphError.GraphError` with `LimitExceeded` if `maxIsoStates` is exceeded or `InvalidArgument` on invalid options.

     Example: `let val p = GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 3, edges = [(0, 1), (1, 2), (2, 0)]}) val t = GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (1, 2), (2, 0), (2, 3)]}) in length (vf2SubgraphIso Induced defaultVf2Options (p, t)) = 6 end` *)
  val vf2SubgraphIso : subgraph_mode -> vf2_options -> GraphCsr.view * GraphCsr.view -> node_id vector list

  (* `wl1Hash opts vw` computes 1-WL color refinement and a canonical 64-bit structural hash.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `rounds < 0` or `nodeColors` length mismatches `vw`.

     Example: `let val g1 = GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (1, 2), (2, 3), (3, 0)]}) val g2 = GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 2), (2, 1), (1, 3), (3, 0)]}) in #hash (wl1Hash {rounds = 4, nodeColors = NONE} g1) = #hash (wl1Hash {rounds = 4, nodeColors = NONE} g2) end` *)
  val wl1Hash : {rounds : int, nodeColors : int vector option} -> GraphCsr.view -> wl_result

  (* `canonicalNauty opts vw` computes canonical vertex ordering, automorphism generators, group size, and orbits.

     Raises: `GraphError.GraphError` with `LimitExceeded` if `maxIsoStates` is exceeded or `InvalidArgument` on bad inputs.

     Example: `let val k4 = GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (0, 2), (0, 3), (1, 2), (1, 3), (2, 3)]}) in #groupSize (canonicalNauty {limits = GraphLimits.defaultLimits, nodeColors = NONE} k4) = 24 end` *)
  val canonicalNauty : {limits : GraphLimits.limits, nodeColors : int vector option} -> GraphCsr.view -> nauty_result

  (* `canonicalForm (vw, order)` materializes the canonical relabeled `GraphCsr.t` for `order`.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `order` is not a valid bijection of active nodes of `vw`. *)
  val canonicalForm : GraphCsr.view * node_id vector -> GraphCsr.t
end
