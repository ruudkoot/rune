(* GML (Graph Modeling Language) iterative depth-capped lexer, parser, AST,
   `lib/pretty` serializer, and `Graph.t` converter.

   Area: Data formats *)
signature GML =
sig
  (* A GML AST value. *)
  datatype value =
      GmlInt of IntInf.int
    | GmlReal of real
    | GmlString of string
    | GmlList of (string * value) list

  (* Top-level GML document as an ordered list of key-value pairs. *)
  type document = (string * value) list

  (* Node payload extracted by `toGraph` preserving `id`, `label`, and extra attributes such as `graphics`. *)
  type node_payload = {
    gmlId : IntInf.int,
    label : string option,
    attrs : (string * value) list
  }

  (* Edge payload extracted by `toGraph` preserving `label` and extra attributes such as `graphics`. *)
  type edge_payload = {
    label : string option,
    attrs : (string * value) list
  }

  (* ---- Decoding & Encoding ---- *)

  (* `decode text` parses a GML document using `GraphIoLimits.defaultLimits`.

     Raises: `GraphIoError.GraphIoError` on syntax errors or limit violations.

     Example: `length (decode "graph [ node [ id 1 ] ]") = 1` *)
  val decode : string -> document

  (* `decodeWith lim text` parses a GML document enforcing `lim` (iterative, bounded by `#maxDepth lim`).

     Raises: `GraphIoError.GraphIoError` on syntax errors or limit violations. *)
  val decodeWith : GraphIoLimits.limits -> string -> document

  (* `decodeFile lim path` reads and parses a GML file from `path` enforcing `lim`.

     Raises: `GraphIoError.GraphIoError` on I/O, syntax, or limit errors. *)
  val decodeFile : GraphIoLimits.limits -> string -> document

  (* `toDoc doc` renders `doc` as a `Pretty.doc`. *)
  val toDoc : document -> unit Pretty.doc

  (* `encode doc` serializes `doc` formatted at 80 columns. *)
  val encode : document -> string

  (* `encodePretty width doc` serializes `doc` formatted at `width` columns via `lib/pretty`. *)
  val encodePretty : int -> document -> string

  (* `encodeFile path doc` atomically writes `encode doc` to `path`.

     Raises: `GraphIoError.GraphIoError` on I/O failure. *)
  val encodeFile : string -> document -> unit

  (* ---- AST Query Helpers ---- *)

  (* `findAttr (key, kvs)` returns the first value bound to `key` in `kvs`, or `NONE`. *)
  val findAttr : string * (string * value) list -> value option

  (* `findInt (key, kvs)` returns the integer bound to `key`, or `NONE`. *)
  val findInt : string * (string * value) list -> IntInf.int option

  (* `findReal (key, kvs)` returns the real (or widened integer) bound to `key`, or `NONE`. *)
  val findReal : string * (string * value) list -> real option

  (* `findString (key, kvs)` returns the string bound to `key`, or `NONE`. *)
  val findString : string * (string * value) list -> string option

  (* `findList (key, kvs)` returns the nested key-value list bound to `key`, or `NONE`. *)
  val findList : string * (string * value) list -> (string * value) list option

  (* ---- Graph Conversion ---- *)

  (* `toGraph doc` converts the `graph [...]` block of `doc` into a `Graph.t` and GML-id mapping.

     Raises: `GraphIoError.GraphIoError` on missing graph/ids, unknown endpoints, or limit overflow. *)
  val toGraph : document -> {
    graph : (node_payload, edge_payload) Graph.t,
    nodeIds : (IntInf.int * Graph.node_id) list,
    graphAttrs : (string * value) list
  }

  (* `toGraphWithLimits lim doc` converts `doc` to `Graph.t` enforcing `lim`.

     Raises: `GraphIoError.GraphIoError` on invalid structure or limit overflow. *)
  val toGraphWithLimits : GraphIoLimits.limits -> document -> {
    graph : (node_payload, edge_payload) Graph.t,
    nodeIds : (IntInf.int * Graph.node_id) list,
    graphAttrs : (string * value) list
  }

  (* `fromGraph spec` constructs a GML `document` from a `Graph.t`. *)
  val fromGraph : {
    graph : (node_payload, edge_payload) Graph.t,
    graphAttrs : (string * value) list
  } -> document
end
