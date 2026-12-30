(* Constant-memory streaming graph codecs over `lib/io` and `lib/csv`.

   Supports Matrix Market (.mtx), DIMACS (.gr, .max, .col), Pajek (.net), and
   CSV/TSV/EdgeList/AdjacencyList with pre-allocation bounds enforcement.

   Area: Data formats *)
signature GRAPH_STREAM_IO =
sig
  (* Matrix Market coordinate or dense array representation. *)
  datatype mtx_format = MtxCoordinate | MtxArray

  (* Matrix Market scalar field type. *)
  datatype mtx_field = MtxReal | MtxInteger | MtxComplex | MtxPattern

  (* Matrix Market structural symmetry. *)
  datatype mtx_symmetry = MtxGeneral | MtxSymmetric | MtxSkewSymmetric | MtxHermitian

  (* Parsed `%%MatrixMarket` header banner and dimensions. *)
  type mtx_header = {
    format : mtx_format,
    field : mtx_field,
    symmetry : mtx_symmetry,
    rows : int,
    cols : int,
    nnz : int
  }

  (* DIMACS problem classification. *)
  datatype dimacs_kind =
      DimacsShortestPath  (* `p sp n m` with `a u v w` arcs. *)
    | DimacsMaxFlow       (* `p max n m` with `n u s|t` and `a u v cap`. *)
    | DimacsColoring      (* `p edge n m` / `p col n m` with `e u v` undirected edges. *)

  (* Pajek vertex metadata (`*Vertices`). *)
  type pajek_node = {
    pajekId : int,
    label : string option,
    coords : (real * real * real) option
  }

  (* Options for streaming CSV/TSV edge-list ingestion and emission. *)
  type csv_options = {
    delim : char,
    hasHeader : bool,
    srcCol : int,
    dstCol : int,
    weightCol : int option,
    directed : bool
  }

  (* Default comma-separated edge-list options (`srcCol = 0`, `dstCol = 1`, `weightCol = SOME 2`). *)
  val defaultCsvOptions : csv_options

  (* Tab-separated edge-list options (`delim = #"\t"`). *)
  val tsvEdgeOptions : csv_options

  (* ---- Matrix Market (.mtx) ---- *)

  (* `foldMatrixMarket lim src onHeader onEntry` streams `.mtx` entries in constant memory, validating dimensions against `lim` before calling `onHeader`.

     Raises: `GraphIoError.GraphIoError` on malformed headers, entries, or limit violations. *)
  val foldMatrixMarket : GraphIoLimits.limits -> ByteSource.source -> (mtx_header -> 'a) -> (int * int * real * 'a -> 'a) -> 'a

  (* `readMatrixMarket src` reads a Matrix Market `.mtx` stream into a `Graph.t` using `GraphIoLimits.defaultLimits`.

     Raises: `GraphIoError.GraphIoError` on syntax errors or limit violations. *)
  val readMatrixMarket : ByteSource.source -> {header : mtx_header, graph : (unit, real) Graph.t}

  (* `readMatrixMarketWith lim src` reads a Matrix Market `.mtx` stream enforcing `lim` prior to allocation.

     Raises: `GraphIoError.GraphIoError` on syntax errors or limit violations. *)
  val readMatrixMarketWith : GraphIoLimits.limits -> ByteSource.source -> {header : mtx_header, graph : (unit, real) Graph.t}

  (* `writeMatrixMarket (sink, hdr, g)` writes `g` as a Matrix Market `.mtx` stream to `sink`. *)
  val writeMatrixMarket : ByteSink.sink * mtx_header * ('n, real) Graph.t -> unit

  (* ---- DIMACS (.gr, .max, .col) ---- *)

  (* `foldDimacs lim src onProblem onNodeRole onArc` streams DIMACS records in constant memory, checking `n` and `m` against `lim` on the `p` line.

     Raises: `GraphIoError.GraphIoError` on malformed records or limit violations. *)
  val foldDimacs : GraphIoLimits.limits -> ByteSource.source ->
    (dimacs_kind * int * int -> 'a) ->
    (int * string * 'a -> 'a) ->
    (int * int * real * 'a -> 'a) -> 'a

  (* `readDimacs src` reads a DIMACS `.gr`, `.max`, or `.col` stream using `GraphIoLimits.defaultLimits`.

     Raises: `GraphIoError.GraphIoError` on syntax errors or limit violations. *)
  val readDimacs : ByteSource.source -> {
    kind : dimacs_kind,
    graph : (unit, real) Graph.t,
    sourceNode : int option,
    sinkNode : int option
  }

  (* `readDimacsWith lim src` reads a DIMACS stream enforcing `lim` prior to allocation.

     Raises: `GraphIoError.GraphIoError` on syntax errors or limit violations. *)
  val readDimacsWith : GraphIoLimits.limits -> ByteSource.source -> {
    kind : dimacs_kind,
    graph : (unit, real) Graph.t,
    sourceNode : int option,
    sinkNode : int option
  }

  (* `writeDimacs (sink, kind, spec)` writes a DIMACS `.gr`, `.max`, or `.col` graph to `sink`. *)
  val writeDimacs : ByteSink.sink * dimacs_kind * {
    sourceNode : int option,
    sinkNode : int option,
    graph : ('n, real) Graph.t
  } -> unit

  (* ---- Pajek (.net) ---- *)

  (* `foldPajek lim src onVerts onNode onEdge init` streams a Pajek `.net` file in constant memory.

     Raises: `GraphIoError.GraphIoError` on malformed records or limit violations. *)
  val foldPajek : GraphIoLimits.limits -> ByteSource.source ->
    (int * 'a -> 'a) ->
    (pajek_node * 'a -> 'a) ->
    (int * int * real * bool * 'a -> 'a) ->
    'a -> 'a

  (* `readPajek src` reads a Pajek `.net` stream using `GraphIoLimits.defaultLimits`.

     Raises: `GraphIoError.GraphIoError` on syntax errors or limit violations. *)
  val readPajek : ByteSource.source -> (pajek_node, real) Graph.t

  (* `readPajekWith lim src` reads a Pajek `.net` stream enforcing `lim` prior to allocation.

     Raises: `GraphIoError.GraphIoError` on syntax errors or limit violations. *)
  val readPajekWith : GraphIoLimits.limits -> ByteSource.source -> (pajek_node, real) Graph.t

  (* `writePajek (sink, g)` writes `g` in Pajek `.net` format to `sink`. *)
  val writePajek : ByteSink.sink * (pajek_node, real) Graph.t -> unit

  (* ---- CSV / TSV / EdgeList / AdjacencyList ---- *)

  (* `foldCsvEdges lim opts src f init` streams edge rows over `CsvStream` in constant memory.

     Raises: `GraphIoError.GraphIoError` on malformed CSV rows, missing columns, or limit violations. *)
  val foldCsvEdges : GraphIoLimits.limits -> csv_options -> ByteSource.source -> (string * string * real * 'a -> 'a) -> 'a -> 'a

  (* `readCsvEdges lim opts src` reads a CSV/TSV edge list into a `Graph.t` enforcing `lim`.

     Raises: `GraphIoError.GraphIoError` on syntax errors or limit violations. *)
  val readCsvEdges : GraphIoLimits.limits -> csv_options -> ByteSource.source -> (string, real) Graph.t

  (* `writeCsvEdges opts (sink, g)` writes `g` as an RFC 4180 CSV/TSV edge list via `CsvStream`. *)
  val writeCsvEdges : csv_options -> ByteSink.sink * (string, real) Graph.t -> unit

  (* `foldEdgeList lim src f init` streams whitespace/tab/comma-delimited `src dst [weight]` lines in constant memory.

     Raises: `GraphIoError.GraphIoError` on malformed lines or limit violations. *)
  val foldEdgeList : GraphIoLimits.limits -> ByteSource.source -> (string * string * real * 'a -> 'a) -> 'a -> 'a

  (* `readEdgeList lim dir src` reads an edge-list stream into a `Graph.t` enforcing `lim`.

     Raises: `GraphIoError.GraphIoError` on syntax errors or limit violations. *)
  val readEdgeList : GraphIoLimits.limits -> GraphCsr.direction -> ByteSource.source -> (string, real) Graph.t

  (* `writeEdgeList (sink, nodeLabel, edgeWeight, g)` writes `g` as a plain edge list to `sink`. *)
  val writeEdgeList : ByteSink.sink * ('n -> string) * ('e -> real option) * ('n, 'e) Graph.t -> unit

  (* `foldAdjList lim src f init` streams `node: nbr1 nbr2 ...` or `node nbr1 nbr2 ...` lines in constant memory.

     Raises: `GraphIoError.GraphIoError` on malformed lines or limit violations. *)
  val foldAdjList : GraphIoLimits.limits -> ByteSource.source -> (string * string list * 'a -> 'a) -> 'a -> 'a

  (* `readAdjList lim dir src` reads an adjacency-list stream into a `Graph.t` enforcing `lim`.

     Raises: `GraphIoError.GraphIoError` on syntax errors or limit violations. *)
  val readAdjList : GraphIoLimits.limits -> GraphCsr.direction -> ByteSource.source -> (string, unit) Graph.t

  (* `writeAdjList (sink, nodeLabel, g)` writes `g` in `node: nbr1 nbr2` adjacency-list format to `sink`. *)
  val writeAdjList : ByteSink.sink * ('n -> string) * ('n, 'e) Graph.t -> unit
end
