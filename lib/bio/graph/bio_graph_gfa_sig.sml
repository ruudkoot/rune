(* Bidirectional bridge between GFA 1.0/1.1/2.0 sequence/pangenome graphs
   (`BioGfa.graph`) and Rune's general graph library (`lib/graph` `Graph.t` and
   `GraphCsr.t`), plus bidirected bubble/superbubble detection, tip pruning,
   and shortest-walk queries.

   Area: Science and engineering *)
signature BIO_GRAPH_GFA =
sig
  (* ---- Types ---- *)

  (* Double-stranded vertex `(segmentName, orient)` in a bidirected sequence graph. *)
  type vertex_label = {
    segmentName : string,
    orient : BioGfa.orient,
    length : Int64.int
  }

  (* Directed overlap edge label carrying CIGAR overlap length. *)
  type edge_label = {
    overlap : BioSam.cigar_op list,
    overlapLen : Int64.int
  }

  (* Detected ultrabubble / superbubble bounded by entrance and exit oriented vertices. *)
  type superbubble = {
    source : BioGfa.oriented_seg,
    sink : BioGfa.oriented_seg,
    interior : BioGfa.oriented_seg list
  }

  (* ---- Conversions & Graph Algorithms ---- *)

  (* `toDirectedGraph g` converts bidirected `BioGfa.graph` `g` into a double-stranded directed `(vertex_label, edge_label) Graph.t`. *)
  val toDirectedGraph : BioGfa.graph -> (vertex_label, edge_label) Graph.t

  (* `toCsr g` converts `g` into a compact `GraphCsr.t` weighted by segment lengths for fast traversal and flow queries. *)
  val toCsr : BioGfa.graph -> {csr : GraphCsr.t, vertices : vertex_label vector}

  (* `fromDirectedGraph {version, seqs} gr` projects a directed assembly graph back into a valid `BioGfa.graph`. *)
  val fromDirectedGraph : {
    version : BioGfa.version,
    seqs : (string * BioSeq.seq) list
  } -> (vertex_label, edge_label) Graph.t -> BioGfa.graph

  (* `connectedComponents g` partitions segments of `g` into weakly connected subgraphs via `lib/graph`. *)
  val connectedComponents : BioGfa.graph -> string list list

  (* `findSuperbubbles g` detects all acyclic superbubbles / snarls in `g` in linear time. *)
  val findSuperbubbles : BioGfa.graph -> superbubble list

  (* `pruneTips {maxTipLength} g` removes dead-end tips shorter than `maxTipLength` bp and returns the cleaned GFA graph. *)
  val pruneTips : {maxTipLength : Int64.int} -> BioGfa.graph -> BioGfa.graph

  (* `shortestWalk (g, startSeg, endSeg)` finds the minimum-base-length oriented walk between `startSeg` and `endSeg`. *)
  val shortestWalk : BioGfa.graph * BioGfa.oriented_seg * BioGfa.oriented_seg -> BioGfa.oriented_seg list option
end
