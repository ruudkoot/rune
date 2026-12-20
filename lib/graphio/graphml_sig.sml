(* W3C GraphML 1.0/1.1 reader, writer, typed key resolver, compound hierarchy
   extractor, and lossless extension preservation (e.g. yFiles).

   Area: Data formats *)
signature GRAPH_ML =
sig
  (* Attribute inside a preserved GraphML-native XML extension element. *)
  type ext_attr = {
    uri : string option,
    prefix : string option,
    localName : string,
    value : string
  }

  (* GraphML-native XML extension node preserving non-GraphML `<data>` payloads. *)
  datatype ext_node =
      ExtElem of {
        uri : string option,
        prefix : string option,
        localName : string,
        attrs : ext_attr list,
        children : ext_node list
      }
    | ExtText of string

  (* Record representation of a preserved GraphML-native XML extension element. *)
  type ext_elem = {
    uri : string option,
    prefix : string option,
    localName : string,
    attrs : ext_attr list,
    children : ext_node list
  }

  (* GraphML `<key for="...">` target domain. *)
  datatype key_domain =
      ForAll
    | ForGraphMl
    | ForGraph
    | ForNode
    | ForEdge
    | ForHyperedge
    | ForPort
    | ForEndpoint

  (* GraphML `<key attr.type="...">` scalar type. *)
  datatype attr_type =
      AttrBoolean
    | AttrInt
    | AttrLong
    | AttrFloat
    | AttrDouble
    | AttrString

  (* Payload inside a `<data>` or `<default>` element. *)
  datatype data_value =
      DataText of string
    | DataXml of ext_node list

  (* GraphML `<key>` schema declaration. *)
  type key_def = {
    id : string,
    domain : key_domain,
    attrName : string,
    attrType : attr_type,
    defaultVal : data_value option,
    yfilesType : string option
  }

  (* GraphML `<data key="...">` entry. *)
  type data_entry = {
    key : string,
    value : data_value
  }

  (* GraphML `<port>` declaration on a node. *)
  type port_def = {
    name : string,
    desc : string option,
    data : data_entry list
  }

  (* GraphML `<endpoint>` inside a `<hyperedge>`. *)
  type endpoint_def = {
    id : string option,
    node : string,
    port : string option,
    epType : string option,
    desc : string option
  }

  (* GraphML edge directionality override or graph default. *)
  datatype edge_dir =
      DefaultDir
    | Directed
    | Undirected

  (* GraphML `<edge>` declaration. *)
  type edge_def = {
    id : string option,
    source : string,
    target : string,
    sourcePort : string option,
    targetPort : string option,
    directed : bool option,
    desc : string option,
    data : data_entry list
  }

  (* GraphML `<hyperedge>` declaration. *)
  type hyperedge_def = {
    id : string option,
    desc : string option,
    endpoints : endpoint_def list,
    data : data_entry list
  }

  (* GraphML `<graph>` block, mutually recursive with nested compound `<node>`s. *)
  datatype graph_def = GraphDef of {
    id : string option,
    edgeDefault : edge_dir,
    desc : string option,
    data : data_entry list,
    nodes : node_def list,
    edges : edge_def list,
    hyperedges : hyperedge_def list
  }
  (* GraphML `<node>` declaration, optionally containing a nested `<graph>`. *)
  and node_def = NodeDef of {
    id : string,
    desc : string option,
    data : data_entry list,
    ports : port_def list,
    subgraph : graph_def option
  }

  (* Parsed GraphML document. *)
  type document = {
    keys : key_def list,
    data : data_entry list,
    desc : string option,
    graphs : graph_def list
  }

  (* Node payload produced by `toGraph`. *)
  type node_payload = {
    mlId : string,
    desc : string option,
    data : data_entry list,
    ports : port_def list
  }

  (* Edge payload produced by `toGraph`. *)
  type edge_payload = {
    mlId : string option,
    desc : string option,
    srcPort : string option,
    dstPort : string option,
    data : data_entry list
  }

  (* Hyperedge payload produced by `toHypergraph`. *)
  type hyperedge_payload = {
    mlId : string option,
    desc : string option,
    endpoints : endpoint_def list,
    data : data_entry list
  }

  (* ---- Decoding & Encoding ---- *)

  (* `decode text` parses a GraphML document string using `GraphIoLimits.defaultLimits`.

     Raises: `GraphIoError.GraphIoError` on malformed XML/GraphML or resource limit violations.

     Example: `length (#graphs (decode "<graphml><graph edgedefault=\"directed\"><node id=\"a\"/></graph></graphml>")) = 1` *)
  val decode : string -> document

  (* `decodeWith lim text` parses a GraphML document string enforcing `lim`.

     Raises: `GraphIoError.GraphIoError` on malformed XML/GraphML or limit violations. *)
  val decodeWith : GraphIoLimits.limits -> string -> document

  (* `decodeFile lim path` reads and parses a GraphML file from `path` enforcing `lim`.

     Raises: `GraphIoError.GraphIoError` on I/O, syntax, validation, or limit errors. *)
  val decodeFile : GraphIoLimits.limits -> string -> document

  (* `encode doc` serializes `doc` as compact W3C GraphML 1.1 XML. *)
  val encode : document -> string

  (* `encodePretty width doc` serializes `doc` as pretty-printed W3C GraphML 1.1 XML at width `width`. *)
  val encodePretty : int -> document -> string

  (* `encodeFile path doc` atomically writes `encode doc` to `path`.

     Raises: `GraphIoError.GraphIoError` on I/O failure. *)
  val encodeFile : string -> document -> unit

  (* ---- Typed Key & Data Resolution ---- *)

  (* `resolveData keys entries keyId` returns the explicit value for `keyId` in `entries`, or its key default if declared. *)
  val resolveData : key_def list -> data_entry list -> string -> data_value option

  (* `getString keys entries keyId` resolves `keyId` as a plain string if present and textual. *)
  val getString : key_def list -> data_entry list -> string -> string option

  (* `getInt keys entries keyId` resolves `keyId` as an integer if valid. *)
  val getInt : key_def list -> data_entry list -> string -> int option

  (* `getReal keys entries keyId` resolves `keyId` as a finite real if valid. *)
  val getReal : key_def list -> data_entry list -> string -> real option

  (* `getBool keys entries keyId` resolves `keyId` as a boolean (`true`/`false`/`1`/`0`) if valid. *)
  val getBool : key_def list -> data_entry list -> string -> bool option

  (* ---- Graph Conversion ---- *)

  (* `toGraph doc` converts `doc` into a `Graph.t`, compound `GraphHierarchy.t`, cluster map, and hyperedges.

     Raises: `GraphIoError.GraphIoError` on missing endpoints, duplicate node ids, or limit overflow. *)
  val toGraph : document -> {
    graph : (node_payload, edge_payload) Graph.t,
    hierarchy : GraphHierarchy.t,
    clusterMap : (GraphHierarchy.cluster_id * string option) list,
    hyperedges : hyperedge_def list,
    keys : key_def list
  }

  (* `toGraphWithLimits lim doc` converts `doc` to a graph and hierarchy enforcing `lim`.

     Raises: `GraphIoError.GraphIoError` on invalid references or limit overflow. *)
  val toGraphWithLimits : GraphIoLimits.limits -> document -> {
    graph : (node_payload, edge_payload) Graph.t,
    hierarchy : GraphHierarchy.t,
    clusterMap : (GraphHierarchy.cluster_id * string option) list,
    hyperedges : hyperedge_def list,
    keys : key_def list
  }

  (* `toHypergraph doc` extracts all nodes and hyperedges of `doc` into a `GraphHyper.t`.

     Raises: `GraphIoError.GraphIoError` on missing endpoint references or limit overflow. *)
  val toHypergraph : document -> (node_payload, hyperedge_payload) GraphHyper.t

  (* `fromGraph spec` builds a GraphML `document` from a `Graph.t` and optional compound `GraphHierarchy.t`. *)
  val fromGraph : {
    id : string option,
    keys : key_def list,
    graph : (node_payload, edge_payload) Graph.t,
    hierarchy : GraphHierarchy.t option
  } -> document
end
