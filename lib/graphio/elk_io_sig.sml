(* Eclipse Layout Kernel (ELK) JSON and ELKT text DSL parser, emitter, and
   compound hierarchy `Graph.t` converter.

   Area: Data formats *)
signature ELK_IO =
sig
  (* ELK-native JSON extension AST (isolated from `lib/json`). *)
  datatype ext_json =
      JsonNull
    | JsonBool of bool
    | JsonNumber of string
    | JsonString of string
    | JsonArray of ext_json list
    | JsonObject of (string * ext_json) list

  (* 2D point in ELK coordinates. *)
  type point = {x : real, y : real}

  (* Routed ELK edge section geometry (`startPoint`, `endPoint`, `bendPoints`). *)
  type edge_section = {
    id : string option,
    startPoint : point,
    endPoint : point,
    bendPoints : point list,
    incomingShape : string option,
    outgoingShape : string option,
    incomingSections : string list,
    outgoingSections : string list
  }

  (* ELK label attached to a node, port, or edge. *)
  type elk_label = {
    id : string option,
    text : string,
    x : real option,
    y : real option,
    width : real option,
    height : real option,
    layoutOptions : (string * string) list
  }

  (* ELK port attached to a node. *)
  type elk_port = {
    id : string,
    x : real option,
    y : real option,
    width : real option,
    height : real option,
    labels : elk_label list,
    layoutOptions : (string * string) list,
    properties : (string * ext_json) list
  }

  (* ELK edge (supports hyperedges via `sources`/`targets`, sections, and junction points). *)
  type elk_edge = {
    id : string,
    sources : string list,
    targets : string list,
    labels : elk_label list,
    sections : edge_section list,
    junctionPoints : point list,
    layoutOptions : (string * string) list,
    properties : (string * ext_json) list
  }

  (* Recursive ELK compound node containing `ports`, `children`, `edges`, and `layoutOptions`. *)
  datatype elk_node = ElkNode of {
    id : string,
    x : real option,
    y : real option,
    width : real option,
    height : real option,
    labels : elk_label list,
    ports : elk_port list,
    children : elk_node list,
    edges : elk_edge list,
    layoutOptions : (string * string) list,
    properties : (string * ext_json) list
  }

  (* ---- ELK JSON Decoding & Encoding ---- *)

  (* `decodeJson text` parses an ELK JSON graph string using `GraphIoLimits.defaultLimits`.

     Raises: `GraphIoError.GraphIoError` on malformed JSON/ELK or limit violations.

     Example: `let val ElkNode r = decodeJson "{\"id\":\"root\",\"children\":[{\"id\":\"a\"}]}" in length (#children r) = 1 end` *)
  val decodeJson : string -> elk_node

  (* `decodeJsonWith lim text` parses an ELK JSON graph string enforcing `lim`.

     Raises: `GraphIoError.GraphIoError` on malformed JSON/ELK or limit violations. *)
  val decodeJsonWith : GraphIoLimits.limits -> string -> elk_node

  (* `decodeJsonFile lim path` reads and parses an ELK JSON file from `path` enforcing `lim`.

     Raises: `GraphIoError.GraphIoError` on I/O, syntax, or limit errors. *)
  val decodeJsonFile : GraphIoLimits.limits -> string -> elk_node

  (* `encodeJson node` serializes `node` as compact ELK JSON. *)
  val encodeJson : elk_node -> string

  (* `encodeJsonPretty width node` serializes `node` as pretty-printed ELK JSON at width `width`. *)
  val encodeJsonPretty : int -> elk_node -> string

  (* ---- ELKT Text DSL Decoding & Encoding ---- *)

  (* `decodeElkt text` parses an ELKT text DSL graph using `GraphIoLimits.defaultLimits`.

     Raises: `GraphIoError.GraphIoError` on syntax errors or limit violations.

     Example: `let val ElkNode r = decodeElkt "node n1\nnode n2\nedge n1 -> n2" in length (#children r) = 2 andalso length (#edges r) = 1 end` *)
  val decodeElkt : string -> elk_node

  (* `decodeElktWith lim text` parses an ELKT text DSL graph enforcing `lim`.

     Raises: `GraphIoError.GraphIoError` on syntax errors or limit violations. *)
  val decodeElktWith : GraphIoLimits.limits -> string -> elk_node

  (* `decodeElktFile lim path` reads and parses an ELKT file from `path` enforcing `lim`.

     Raises: `GraphIoError.GraphIoError` on I/O, syntax, or limit errors. *)
  val decodeElktFile : GraphIoLimits.limits -> string -> elk_node

  (* `encodeElkt node` serializes `node` in ELKT text DSL format. *)
  val encodeElkt : elk_node -> string

  (* ---- Graph Conversion ---- *)

  (* `toGraph root` flattens `root`'s compound children and edges into a `Graph.t` and `GraphHierarchy.t`.

     Raises: `GraphIoError.GraphIoError` on missing endpoints, duplicate ids, or limit overflow. *)
  val toGraph : elk_node -> {
    graph : (elk_node, elk_edge) Graph.t,
    hierarchy : GraphHierarchy.t,
    nodeIds : (string * Graph.node_id) list,
    portOwners : (string * string) list
  }

  (* `toGraphWithLimits lim root` converts `root` into `Graph.t` and `GraphHierarchy.t` enforcing `lim`.

     Raises: `GraphIoError.GraphIoError` on invalid references or limit overflow. *)
  val toGraphWithLimits : GraphIoLimits.limits -> elk_node -> {
    graph : (elk_node, elk_edge) Graph.t,
    hierarchy : GraphHierarchy.t,
    nodeIds : (string * Graph.node_id) list,
    portOwners : (string * string) list
  }

  (* `fromGraph spec` constructs an `elk_node` tree from a `Graph.t` and optional `GraphHierarchy.t`. *)
  val fromGraph : {
    rootId : string,
    layoutOptions : (string * string) list,
    graph : ('n, 'e) Graph.t,
    hierarchy : GraphHierarchy.t option,
    nodeInfo : Graph.node_id * 'n -> {
      id : string,
      label : string option,
      x : real option,
      y : real option,
      width : real option,
      height : real option,
      ports : elk_port list,
      layoutOptions : (string * string) list
    },
    edgeInfo : Graph.edge_id * 'e -> {
      id : string,
      label : string option,
      srcPort : string option,
      dstPort : string option,
      sections : edge_section list,
      junctionPoints : point list,
      layoutOptions : (string * string) list
    }
  } -> elk_node
end
