(* McKay Graph6, Sparse6, and Digraph6 single-graph and streaming multi-graph
   codecs with strict header validation prior to allocation.

   Area: Data formats *)
signature GRAPH6 =
sig
  (* McKay ASCII-packed graph encoding format. *)
  datatype format =
      FormatGraph6    (* Simple undirected graphs (`>>graph6<<`). *)
    | FormatSparse6   (* Sparse undirected multigraphs with optional self-loops (`:`). *)
    | FormatDigraph6  (* Directed graphs with optional self-loops (`&`). *)

  (* Constant-memory streaming multi-graph reader (one graph per line). *)
  type reader

  (* Streaming multi-graph writer. *)
  type writer

  (* ---- Single-Graph Decoding & Encoding ---- *)

  (* `decodeGraph6 text` parses a single Graph6 line using `GraphIoLimits.defaultLimits`.

     Raises: `GraphIoError.GraphIoError` on malformed headers, length mismatch, or limit violations.

     Example: `Graph.nodeCount (decodeGraph6 "Bw") = 3 andalso Graph.edgeCount (decodeGraph6 "Bw") = 3` *)
  val decodeGraph6 : string -> (unit, unit) Graph.t

  (* `decodeGraph6With lim text` parses a single Graph6 line validating `n` and payload length against `lim` before allocation.

     Raises: `GraphIoError.GraphIoError` on invalid input or limit overflow. *)
  val decodeGraph6With : GraphIoLimits.limits -> string -> (unit, unit) Graph.t

  (* `decodeSparse6 text` parses a single Sparse6 line using `GraphIoLimits.defaultLimits`.

     Raises: `GraphIoError.GraphIoError` on malformed headers or limit violations.

     Example: `Graph.nodeCount (decodeSparse6 ":Fa@x^") = 7` *)
  val decodeSparse6 : string -> (unit, unit) Graph.t

  (* `decodeSparse6With lim text` parses a single Sparse6 line validating `n` against `lim` before allocation.

     Raises: `GraphIoError.GraphIoError` on invalid input or limit overflow. *)
  val decodeSparse6With : GraphIoLimits.limits -> string -> (unit, unit) Graph.t

  (* `decodeDigraph6 text` parses a single Digraph6 line using `GraphIoLimits.defaultLimits`.

     Raises: `GraphIoError.GraphIoError` on malformed headers, length mismatch, or limit violations.

     Example: `Graph.direction (decodeDigraph6 "&AO") = GraphCsr.Directed` *)
  val decodeDigraph6 : string -> (unit, unit) Graph.t

  (* `decodeDigraph6With lim text` parses a single Digraph6 line validating `n` and payload length against `lim` before allocation.

     Raises: `GraphIoError.GraphIoError` on invalid input or limit overflow. *)
  val decodeDigraph6With : GraphIoLimits.limits -> string -> (unit, unit) Graph.t

  (* `decodeAuto text` detects `FormatGraph6`, `FormatSparse6`, or `FormatDigraph6` and decodes `text`.

     Raises: `GraphIoError.GraphIoError` on malformed input or limit overflow. *)
  val decodeAuto : string -> (unit, unit) Graph.t

  (* `decodeAutoWith lim text` detects the format and decodes `text` enforcing `lim`.

     Raises: `GraphIoError.GraphIoError` on malformed input or limit overflow. *)
  val decodeAutoWith : GraphIoLimits.limits -> string -> (unit, unit) Graph.t

  (* `encodeGraph6 g` encodes simple undirected graph `g` as a Graph6 string.

     Raises: `GraphIoError.GraphIoError` with `ValidationError` if `g` is directed, has self-loops, or has parallel edges.

     Example: `encodeGraph6 (Graph.fromEdges GraphCsr.Undirected {nodes = [0, 1, 2], edges = [(0, 1, ()), (1, 2, ()), (0, 2, ())]}) = "Bw"` *)
  val encodeGraph6 : ('n, 'e) Graph.t -> string

  (* `encodeSparse6 g` encodes undirected graph `g` (including multiedges and self-loops) as a Sparse6 string.

     Raises: `GraphIoError.GraphIoError` with `ValidationError` if `g` is not `Undirected`. *)
  val encodeSparse6 : ('n, 'e) Graph.t -> string

  (* `encodeDigraph6 g` encodes directed graph `g` as a Digraph6 string.

     Raises: `GraphIoError.GraphIoError` with `ValidationError` if `g` is `Undirected`. *)
  val encodeDigraph6 : ('n, 'e) Graph.t -> string

  (* `encode (fmt, g)` encodes `g` using `fmt`.

     Raises: `GraphIoError.GraphIoError` on incompatible graph direction or properties. *)
  val encode : format * ('n, 'e) Graph.t -> string

  (* ---- Streaming Multi-Graph Reader & Writer ---- *)

  (* `readerFromSource lim src` creates a streaming multi-graph reader over `src` enforcing `lim`.

     Raises: `GraphIoError.GraphIoError` if `lim` is invalid. *)
  val readerFromSource : GraphIoLimits.limits -> ByteSource.source -> reader

  (* `readerFromString lim text` creates a streaming multi-graph reader over `text` enforcing `lim`.

     Raises: `GraphIoError.GraphIoError` if `lim` is invalid. *)
  val readerFromString : GraphIoLimits.limits -> string -> reader

  (* `readerFromFile lim path` opens `path` for constant-memory streaming multi-graph decoding.

     Raises: `GraphIoError.GraphIoError` on invalid limits or file open failure. *)
  val readerFromFile : GraphIoLimits.limits -> string -> reader

  (* `next r` decodes the next graph line from `r`, or `NONE` at EOF.

     Raises: `GraphIoError.GraphIoError` on syntax or limit errors. *)
  val next : reader -> (unit, unit) Graph.t option

  (* `fold f init r` folds all remaining graphs from `r` in constant memory. *)
  val fold : ((unit, unit) Graph.t * 'a -> 'a) -> 'a -> reader -> 'a

  (* `closeReader r` releases any underlying stream held by `r`. *)
  val closeReader : reader -> unit

  (* `writerToSink {format, writeHeader} sink` creates a streaming multi-graph writer over `sink`. *)
  val writerToSink : {format : format, writeHeader : bool} -> ByteSink.sink -> writer

  (* `writeGraph (w, g)` encodes and writes `g` followed by a newline to `w`.

     Raises: `GraphIoError.GraphIoError` if `g` is incompatible with the writer's format. *)
  val writeGraph : writer * ('n, 'e) Graph.t -> unit

  (* `finishWriter w` flushes `w`. *)
  val finishWriter : writer -> unit
end
