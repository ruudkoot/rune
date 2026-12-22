# signature GRAPH_ISO

[Graph](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **GRAPH_ISO**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/graph/graph\_iso\_sig.sml](../../../../lib/graph/graph_iso_sig.sml) |

## Synopsis

```sml
signature GRAPH_ISO
structure GraphIso :> GRAPH_ISO
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GraphIso`](../str/GraphIso.md) | Graph isomorphism (VF2), Weisfeiler-Leman color refinement, and McKay nauty/Traces canonical labeling with Schreier-Sims automorphism groups. | [lib/graph/graph\_iso.sml](../../../../lib/graph/graph_iso.sml) |

Graph isomorphism (VF2), Weisfeiler-Leman color refinement, and McKay
nauty/Traces canonical labeling with Schreier-Sims automorphism groups.

## Interface

<pre>
signature GRAPH_ISO =
sig
  type <a href="#type-node_id">node_id</a> = GraphCsr.node_id
  type <a href="#type-edge_id">edge_id</a> = GraphCsr.edge_id
  datatype <a href="#type-subgraph_mode">subgraph_mode</a> =
      <a href="#con-induced">Induced</a>
    | <a href="#con-monomorphic">Monomorphic</a>
  type <a href="#type-match_predicates">match_predicates</a> = {
    <a href="#fld-match_predicates.nodematch">nodeMatch</a> : (node_id * node_id -&gt; bool) option,
    <a href="#fld-match_predicates.edgematch">edgeMatch</a> : (edge_id * edge_id -&gt; bool) option
  }
  type <a href="#type-vf2_options">vf2_options</a> = {
    <a href="#fld-vf2_options.limits">limits</a> : GraphLimits.limits,
    <a href="#fld-vf2_options.predicates">predicates</a> : match_predicates,
    <a href="#fld-vf2_options.maxmatches">maxMatches</a> : int option
  }
  type <a href="#type-wl_result">wl_result</a> = {
    <a href="#fld-wl_result.hash">hash</a> : Word64.word,
    <a href="#fld-wl_result.colors">colors</a> : int vector,
    <a href="#fld-wl_result.canonicalcounts">canonicalCounts</a> : (Word64.word * int) list,
    <a href="#fld-wl_result.rounds">rounds</a> : int
  }
  type <a href="#type-nauty_result">nauty_result</a> = {
    <a href="#fld-nauty_result.canonicalorder">canonicalOrder</a> : node_id vector,
    <a href="#fld-nauty_result.generators">generators</a> : int vector list,
    <a href="#fld-nauty_result.groupsize">groupSize</a> : IntInf.int,
    <a href="#fld-nauty_result.orbits">orbits</a> : int vector
  }
  val <a href="#val-defaultmatchpredicates">defaultMatchPredicates</a> : match_predicates
  val <a href="#val-defaultvf2options">defaultVf2Options</a> : vf2_options
  val <a href="#val-vf2iso">vf2Iso</a> : vf2_options -&gt; GraphCsr.view * GraphCsr.view -&gt; node_id vector option
  val <a href="#val-vf2alliso">vf2AllIso</a> : vf2_options -&gt; GraphCsr.view * GraphCsr.view -&gt; node_id vector list
  val <a href="#val-vf2subgraphiso">vf2SubgraphIso</a> : subgraph_mode -&gt; vf2_options -&gt; GraphCsr.view * GraphCsr.view -&gt; node_id vector list
  val <a href="#val-wl1hash">wl1Hash</a> : {<a href="#fld-wl1hash.rounds">rounds</a> : int, <a href="#fld-wl1hash.nodecolors">nodeColors</a> : int vector option} -&gt; GraphCsr.view -&gt; wl_result
  val <a href="#val-canonicalnauty">canonicalNauty</a> : {<a href="#fld-canonicalnauty.limits">limits</a> : GraphLimits.limits, <a href="#fld-canonicalnauty.nodecolors">nodeColors</a> : int vector option} -&gt; GraphCsr.view -&gt; nauty_result
  val <a href="#val-canonicalform">canonicalForm</a> : GraphCsr.view * node_id vector -&gt; GraphCsr.t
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

### <a name="type-subgraph_mode"></a>`subgraph_mode`

```sml
datatype subgraph_mode =
    Induced
  | Monomorphic
```

Matching semantics for subgraph isomorphism ([`vf2SubgraphIso`](#val-vf2subgraphiso)).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-induced"></a>`Induced` |  | Preserves both edges and non-edges on the matched vertex image. |
| <a name="con-monomorphic"></a>`Monomorphic` |  | Preserves pattern edges while allowing extra target edges. |

### <a name="type-match_predicates"></a>`match_predicates`

```sml
type match_predicates = {
  nodeMatch : (node_id * node_id -> bool) option,
  edgeMatch : (edge_id * edge_id -> bool) option
}
```

Optional vertex and edge compatibility predicates for VF2 matching.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-match_predicates.nodematch"></a>`nodeMatch` | `(node_id * node_id -> bool) option` | Compatibility of `(patternNode, targetNode)`. |
| <a name="fld-match_predicates.edgematch"></a>`edgeMatch` | `(edge_id * edge_id -> bool) option` | Compatibility of `(patternEdge, targetEdge)`. |

### <a name="type-vf2_options"></a>`vf2_options`

```sml
type vf2_options = {
  limits : GraphLimits.limits,
  predicates : match_predicates,
  maxMatches : int option
}
```

Configuration for VF2 isomorphism and subgraph isomorphism searches.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-vf2_options.limits"></a>`limits` | `GraphLimits.limits` | Resource caps enforcing `maxIsoStates`. |
| <a name="fld-vf2_options.predicates"></a>`predicates` | `match_predicates` | Optional node and edge label predicates. |
| <a name="fld-vf2_options.maxmatches"></a>`maxMatches` | `int option` | Optional limit on returned mappings (`NONE` for all). |

### <a name="type-wl_result"></a>`wl_result`

```sml
type wl_result = {
  hash : Word64.word,
  colors : int vector,
  canonicalCounts : (Word64.word * int) list,
  rounds : int
}
```

Result of 1-WL color refinement ([`wl1Hash`](#val-wl1hash)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-wl_result.hash"></a>`hash` | `Word64.word` | Canonical 64-bit Weisfeiler-Leman graph hash. |
| <a name="fld-wl_result.colors"></a>`colors` | `int vector` | Dense canonical color per vertex (`~1` if filtered). |
| <a name="fld-wl_result.canonicalcounts"></a>`canonicalCounts` | `(Word64.word * int) list` | Sorted `(colorSignature, multiplicity)` histogram. |
| <a name="fld-wl_result.rounds"></a>`rounds` | `int` | Number of refinement rounds executed. |

### <a name="type-nauty_result"></a>`nauty_result`

```sml
type nauty_result = {
  canonicalOrder : node_id vector,
  generators : int vector list,
  groupSize : IntInf.int,
  orbits : int vector
}
```

Result of McKay nauty-style canonical labeling and Schreier-Sims analysis.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nauty_result.canonicalorder"></a>`canonicalOrder` | `node_id vector` | Active vertices ordered by canonical relabeling `newIdx -> oldNode`. |
| <a name="fld-nauty_result.generators"></a>`generators` | `int vector list` | Automorphism group generators indexed by vertex `0 .. n - 1`. |
| <a name="fld-nauty_result.groupsize"></a>`groupSize` | `IntInf.int` | Exact automorphism group order `\|Aut(G)\|`. |
| <a name="fld-nauty_result.orbits"></a>`orbits` | `int vector` | Minimum vertex id in each vertex's orbit (`~1` if filtered). |

### <a name="val-defaultmatchpredicates"></a>`defaultMatchPredicates`

```sml
val defaultMatchPredicates : match_predicates
```

Default VF2 predicates permitting any vertex and edge pairing.

### <a name="val-defaultvf2options"></a>`defaultVf2Options`

```sml
val defaultVf2Options : vf2_options
```

Default VF2 options using [`GraphLimits.defaultLimits`](../sig/GRAPH_LIMITS.md#val-defaultlimits) and unbounded match count.

### <a name="val-vf2iso"></a>`vf2Iso`

```sml
val vf2Iso : vf2_options -> GraphCsr.view * GraphCsr.view -> node_id vector option
```

`vf2Iso opts (pat, tgt)` finds one exact graph isomorphism mapping `pat` onto `tgt`.

Returns `NONE` if no isomorphism exists, or `SOME map` where `Vector.sub (map, u)` is the target vertex (`~1` if filtered).

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `LimitExceeded` if `maxIsoStates` is exceeded or `InvalidArgument` on invalid options.

**Example** `let val g1 = GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 3, edges = [(0, 1), (1, 2)]}) val g2 = GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 3, edges = [(2, 0), (0, 1)]}) in Option.isSome (vf2Iso defaultVf2Options (g1, g2)) end`

### <a name="val-vf2alliso"></a>`vf2AllIso`

```sml
val vf2AllIso : vf2_options -> GraphCsr.view * GraphCsr.view -> node_id vector list
```

`vf2AllIso opts (pat, tgt)` enumerates exact graph isomorphisms from `pat` onto `tgt` up to `maxMatches`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `LimitExceeded` if `maxIsoStates` is exceeded or `InvalidArgument` on invalid options.

### <a name="val-vf2subgraphiso"></a>`vf2SubgraphIso`

```sml
val vf2SubgraphIso : subgraph_mode -> vf2_options -> GraphCsr.view * GraphCsr.view -> node_id vector list
```

`vf2SubgraphIso mode opts (pat, tgt)` enumerates subgraph isomorphisms of `pat` inside `tgt`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `LimitExceeded` if `maxIsoStates` is exceeded or `InvalidArgument` on invalid options.

**Example** `let val p = GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 3, edges = [(0, 1), (1, 2), (2, 0)]}) val t = GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (1, 2), (2, 0), (2, 3)]}) in length (vf2SubgraphIso Induced defaultVf2Options (p, t)) = 6 end`

### <a name="val-wl1hash"></a>`wl1Hash`

```sml
val wl1Hash : {rounds : int, nodeColors : int vector option} -> GraphCsr.view -> wl_result
```

`wl1Hash opts vw` computes 1-WL color refinement and a canonical 64-bit structural hash.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `rounds < 0` or `nodeColors` length mismatches `vw`.

**Example** `let val g1 = GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (1, 2), (2, 3), (3, 0)]}) val g2 = GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 2), (2, 1), (1, 3), (3, 0)]}) in #hash (wl1Hash {rounds = 4, nodeColors = NONE} g1) = #hash (wl1Hash {rounds = 4, nodeColors = NONE} g2) end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-wl1hash.rounds"></a>`rounds` | `int` |  |
| <a name="fld-wl1hash.nodecolors"></a>`nodeColors` | `int vector option` |  |

### <a name="val-canonicalnauty"></a>`canonicalNauty`

```sml
val canonicalNauty : {limits : GraphLimits.limits, nodeColors : int vector option} -> GraphCsr.view -> nauty_result
```

`canonicalNauty opts vw` computes canonical vertex ordering, automorphism generators, group size, and orbits.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `LimitExceeded` if `maxIsoStates` is exceeded or `InvalidArgument` on bad inputs.

**Example** `let val k4 = GraphCsr.fullView (GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 4, edges = [(0, 1), (0, 2), (0, 3), (1, 2), (1, 3), (2, 3)]}) in #groupSize (canonicalNauty {limits = GraphLimits.defaultLimits, nodeColors = NONE} k4) = 24 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-canonicalnauty.limits"></a>`limits` | `GraphLimits.limits` |  |
| <a name="fld-canonicalnauty.nodecolors"></a>`nodeColors` | `int vector option` |  |

### <a name="val-canonicalform"></a>`canonicalForm`

```sml
val canonicalForm : GraphCsr.view * node_id vector -> GraphCsr.t
```

`canonicalForm (vw, order)` materializes the canonical relabeled [`GraphCsr.t`](../sig/GRAPH_CSR.md#type-t) for `order`.

**Raises** [`GraphError.GraphError`](../sig/GRAPH_ERROR.md#exn-grapherror) with `InvalidArgument` if `order` is not a valid bijection of active nodes of `vw`.

---

<sub>Generated by runedoc from lib/graph/graph\_iso\_sig.sml; do not edit.</sub>
